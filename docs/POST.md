# KESTREL post pipeline: exposure, TAA, tonemap and grade

This file covers the passes after lighting: adaptive exposure, the film grade, temporal anti-aliasing and the final encode.

## Pass list and buffers

| Order | Iris program | Source | Reads | Writes |
|---|---|---|---|---|
| 1 | `composite` | `composite_blend.glsl` | colortex0, colortex3 | colortex0 (HDR) |
| 2 | `composite4` | `composite_grade.glsl` | colortex0, image `exposurestate`, colortex2 alpha (TAA only) | colortex2: display encoded image, alpha keeps the gbuffer flags when TAA is on, alpha 1 otherwise |
| 3 | `composite5` | `composite_taa.glsl` | colortex0 (exposure measure), colortex2, colortex5, depthtex0 | colortex5 (history rgb plus depth code in alpha), colortex3 (image to show), image `exposurestate` |
| 4 | `final` | `final.glsl` | colortex3 when TAA or FXAA is on, else colortex2 | screen |

TAA runs after the tonemap, in display encoded color. The history therefore works in the RGBA8 format. Neighbourhood clamping happens on the tonemapped image (fewer fireflies, no HDR clamp tuning). Bloom is applied before `composite4`. History precision is 8 bit.

colortex5 is the TAA history target, used as plain RGBA8 at full resolution with `colortex5Clear = false`. The directive is active only in the multi-line comment block of the three `composite5` thin files. The one-line form in `include/targets.glsl` is ignored by Iris.

`composite5` always runs. If TAA and FXAA are both off it discards every fragment except texel (0, 0), the fragment that writes the exposure state image. Nothing else is read or written. If EXPOSURE_MODE is 0 as well, the pass is an empty full screen pass.

There is no separate exposure program. Exposure is `include/post/exposure.glsl`, called from `composite4` (apply) and `composite5` (state update). A second writer of colortex5 would force a full copy of the history buffer, because Iris flips a buffer on every written pass.

## Exposure

Switch: `EXPOSURE_MODE` 0 fixed plus floor, 1 adaptive. The adaptive state lives in the `exposurestate` image (see ARCHITECTURE.md). The default is 0.

Measure (`exposure_measure`): 20 x 12 = 240 `texelFetch` taps of colortex0 spread over the frame, shifted every frame by a golden ratio offset, mild center weight `exp(-2 d^2)`. Luma per tap is clamped at 4.0 (highlight rejection). Result `avg = 0.5 * arith + 0.5 * geo` (arithmetic and log mean). The single pixel (0, 0) of `composite5` runs it.

Target: `gain = clamp(0.205 / avg, 0.80, max_gain)`.
- `day_w = smoothstep(-0.12, 0.20, sin(2 pi sunAngle))` (1.0 outside the Overworld).
- `open_max = mix(EXPOSURE_NIGHT_GAIN, 1.35, day_w)`, night gain default 2.3.
- `enclosed = 1 - smoothstep(0.15, 0.70, eyeBrightnessSmooth.y / 240)`; `max_gain = mix(open_max, max(open_max, 1.6), enclosed)`.

Adaptation in log2 gain: `k = 1 - exp(-dt / EXPOSURE_ADAPT_TIME)`, `dt = clamp(frameTime, 0, 0.25)` seconds, `EXPOSURE_ADAPT_TIME = 0.8`. This is a time constant (63 percent of a step in 0.8 s), identical for up and down. At 200 FPS `k` is about 0.006 per frame. The 16 bit store resolves 1.2e-4 log2 units, so adaptation stalls only within about 0.02 stops of the target.

State: `rg` = 16 bit value of `(log2_gain + 4) / 8` split over two 8 bit channels, `a = 1` valid. `composite5` writes it in frame N and `composite4` reads it in frame N + 1 (one frame lag). If the state is not valid (alpha 0), the pass uses the target immediately (no smoothing) and `composite4` falls back to gain 1 plus the floor.

Applied in `composite4`: `c *= GRADE_EXPOSURE * 2^EXPOSURE_BIAS * adaptive_gain`.

Fixed arm: no state read, gain `GRADE_EXPOSURE * 2^EXPOSURE_BIAS`, plus `exposure_floor`: `c += tint * a * exp(-luma(c) / (6a))`, `a = EXPOSURE_FLOOR * night * skyLight`, `tint = (0.80, 0.95, 1.20)`, `night = 1 - day_w`, `skyLight = eyeBrightnessSmooth.y / 240`. Default floor 0.0025 (about luma 17 of 255 after the 1/2.2 encode on an otherwise black pixel).

Neither arm changes `NIGHT_BRIGHTNESS`. The two stack.

## Tonemap and grade (composite4 order)

1. Exposure and floor (above).
2. `grade_shade` (GRADE_SHADE, default 0): `lit = smoothstep(0.02, 0.30, luma)`, warm exemption `warm = clamp((r - b) / (luma + 0.01), 0, 1)`, `w = (1 - lit) * (1 - smoothstep(0.25, 0.80, warm)) * day_w * GRADE_SHADE`, `c = mix(c, coolHue * luma, w) * (1 - 0.10 w)`, `coolHue = (0.90, 0.98, 1.12) / luma`. A suggested value is 0.66. This is a post-only cool shade grade, because post has no per pixel sun visibility.
3. `tonemap_apply` (needs `GRADE_FILM`, else clamp):
   - `GRADE_CURVE 0` (default): extended Reinhard, white point 4, smoothstep toe blend `GRADE_TOE`, highlight desaturation `GRADE_DESAT`.
   - `GRADE_CURVE 1` (film curve): soften above luma 2 (`k = 0.5`), desaturate by `smoothstep(1, 4, luma) * GRADE_DESAT`, then per channel `xa = x^1.45; y = xa / (xa^0.97 * 1.121794 + 0.315454)` (0.18 in gives 0.2002 out, 16 gives 1.0), then the toe: `mix(y, x, (1 - GRADE_TOE) * (1 - smoothstep(0, 0.1, luma)))` (blend toward gamma below luma 0.1; the curve is within 1 percent of identity at 0.1, so the blend is continuous). Higher `GRADE_TOE` means deeper darks in both curves.
4. `grade_compress` (GRADE_COMPRESS, default 0.6): on tonemapped linear color, HSV style `s = (max - min) / max`, `w = smoothstep(0.35, 0.85, luma)`, cap `mix(1.0, 0.42, w)`, soft knee at 0.6 cap with an exponential approach, chroma scaled about luma by `mix(1, s2 / s, GRADE_COMPRESS)`. Luma is preserved. This limits very saturated bright colors.
5. `grade_saturation` (GRADE_SATURATION, default 1.0, from `color.glsl`), then `grade_vibrance` (`amt = 1 + (GRADE_VIBRANCE - 1) * (1 - s)`, default 1.0). There is no contrast control.
6. `linear_to_display`: pow(1/2.2) by default, exact sRGB with `GRADE_SRGB` (`color.glsl`).
7. Dither: triangular (TPDF) blue noise, added in `composite4` after `linear_to_display`, in every configuration. The peak is 1 LSB (1/255) at display luma 0.45 and above, and 2 LSB at display luma 0.10 and below (smoothstep between). It is the only dither of the pipeline, because colortex2 is RGBA8 and TAA and FXAA read it. `composite5` adds none.

A film style option set: `GRADE_CURVE=1 GRADE_SHADE=0.66 GRADE_VIBRANCE=1.1 EXPOSURE_MODE=1`.

## TAA (TAA_ENABLED, default off)

Per pixel in `composite5` (`taa_resolve`):
- Jitter: Halton (2, 3), period 16, sub pixel offset `taa_jitter_px(frame)` in pixels. The pixel at uv shows the surface at `uv - jitter / res`. The resolve and `deferred2` use `taa_unjitter_uv`.
- Reprojection: camera only. `rel` from depth with `gbufferProjectionInverse`, previous position `rel + cameraPosition - previousCameraPosition`, projected with `gbufferPreviousModelView` and `gbufferPreviousProjection`. Sky pixels (depth 1) skip the camera translation. History is read at `uv_prev + jitter(frame - 1) / res`, so the jitter cancels exactly.
- History fetch: Catmull-Rom, 12 taps (corners dropped), `texelFetch`, so it does not depend on the sampler filter.
- Neighbourhood: 3x3 of colortex2, mean and sigma, box `mean +- 1.25 sigma` limited to the min and max, history clipped toward the box center. Entities (flag 1) use 0.7 sigma.
- Disocclusion: the history alpha stores `log2(1 + distance) / 13`. History is rejected if the stored value at the nearest texel differs from the expected one by 0.02 or more (about 20 percent of the distance) or is 0.
- Hand (flag 2, only where depth is below 1): no history. Entities also use a minimum blend of 0.35.
- Blend: `TAA_BLEND` (0.15) rising to 0.45 with screen space velocity (0.5 to 6 px), luma weighted `w = b / (1 + luma)` against flicker.
- Output: history gets the unsharpened result. The shown image gets `TAA_SHARPEN` (0.15) times (result minus 3x3 mean), clamped to plus or minus 0.08.

Off path: `TAA_ENABLED` off removes jitter, history, flag passthrough and the display copy. `AA_FXAA` (only used when TAA is off) runs `fxaa_lite`, an edge-only 3x3 blur on the display image.

## Jitter wiring

- Gbuffers: `gbuffers_opaque.glsl` and `gbuffers_translucent.glsl` include `/include/post/taa.glsl` and add `gl_Position.xy += taa_jitter_ndc() * gl_Position.w;` under `#if !(GBUF_FLAGS & 2)`. The translucent program defaults `GBUF_FLAGS` to 0, and `world*/gbuffers_hand_water.vsh` defines `GBUF_FLAGS 2`, so both hand programs stay unjittered. With `TAA_ENABLED` off the added term is exactly zero. The sky and shadow programs are not jittered.
- Deferred: `deferred_lighting.glsl` rebuilds its positions from `taa_unjitter_uv`. Any later screen pass that rebuilds positions from depth does the same.
- Voxy: `voxy.json` has no `taaOffset`, so LOD pixels stay unjittered. The resolve still works because it reprojects from the shared depth. `taa.glsl` compiles its jitter functions only outside `LOD_PATH`, and no Voxy program includes it.
- Uniforms: `post_uniforms.glsl` declares only under `STAGE_FRAGMENT` and `PASS_SCREEN`. No other file declares those names.
- Temporal noise: with `TAA_ENABLED` off, `deferred_lighting.glsl` and `gbuffers_translucent.glsl` define `frameCounter` as 0 before including `lighting/surface.glsl`, so the shadow filter rotation does not animate. The macro is placed after the `taa.glsl` include, which keeps the real uniform there.

## Options

| Option | Default | Values | Notes |
|---|---|---|---|
| TAA_ENABLED | off | on/off | selected by `EDGE_SMOOTHING` 2 |
| TAA_BLEND | 0.15 | 0.08 to 0.3 | |
| TAA_SHARPEN | 0.15 | 0 to 0.4 | |
| AA_FXAA | off | on/off | only when TAA is off |
| EXPOSURE_MODE | 0 | 0, 1 | 0 fixed plus floor, 1 adaptive |
| EXPOSURE_BIAS | 0.0 | -1 to 1 stops | |
| EXPOSURE_ADAPT_TIME | 0.8 | 0.4 to 3 s | |
| EXPOSURE_NIGHT_GAIN | 2.3 | 1 to 3 | |
| EXPOSURE_FLOOR | 0.0025 | 0 to 0.01 | |
| GRADE_CURVE | 0 | 0 classic, 1 film | needs GRADE_FILM |
| GRADE_SHADE | 0.0 | 0 to 0.8 | suggested 0.66 |
| GRADE_VIBRANCE | 1.0 | 1.0 to 1.2 | suggested 1.1 |
| GRADE_COMPRESS | 0.6 | 0 to 1 | |
| GRADE_EXPOSURE, GRADE_FILM, GRADE_TOE, GRADE_DESAT, GRADE_SATURATION, GRADE_SRGB, GRADE_DITHER | | | see `settings.glsl` |

## Assumptions

- A pass may read the previous contents of a buffer it writes (used for colortex5 and the colortex2 neighbours).
- `const bool colortex5Clear = false` takes effect only in the multi-line block comment form. If colortex5 were cleared each frame, TAA would see zero history alpha and show the current frame only.
- colortex0 is a floating point HDR target. The exposure measure and the film curve rely on values above 1.0.
- Iris does not add jitter to `gbufferProjection` itself. The jitter is the job of the pack. If Iris did, the unjitter would double count.
- The gbuffer flags survive in the colortex2 alpha. `composite4` copies them through only when TAA is on.
- Voxy depth lives in the vanilla depth buffer (`combined_depth`), so LOD pixels reproject like terrain.

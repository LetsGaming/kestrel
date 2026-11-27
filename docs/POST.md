# KESTREL post pipeline: exposure, TAA, tonemap and grade

This file describes the passes after lighting: adaptive exposure, the film grade, temporal anti-aliasing (TAA) and the final encode.

## Pass list and buffers

| Order | Iris program | Source | Reads | Writes |
|---|---|---|---|---|
| 1 | `composite` | `composite_blend.glsl` | colortex0, colortex3 | colortex0 (HDR) |
| 2 | `composite4` | `composite_grade.glsl` | colortex0, image `exposurestate`, colortex2 alpha (TAA only) | colortex2: display encoded image, alpha keeps the gbuffer flags when TAA is on, alpha 1 otherwise |
| 3 | `composite5` | `composite_taa.glsl` | colortex0 (exposure measure), colortex2, colortex5, depthtex0 | colortex5 (history rgb plus depth code in alpha), colortex3 (image to show), image `exposurestate` |
| 4 | `final` | `final.glsl` | colortex3 when TAA or FXAA is on, else colortex2 | screen |

- TAA runs after the tonemap, in display encoded color. For this reason, the history uses the RGBA8 format and has 8 bit precision.
- The neighbourhood clamp works on the tonemapped image. This gives fewer fireflies and needs no HDR clamp tuning.
- Bloom runs before `composite4`.
- colortex5 is the TAA history target. It is a plain RGBA8 target at full resolution with `colortex5Clear = false`. The directive works only in the multi-line comment block of the three `composite5` thin files. Iris ignores the one-line form in `include/targets.glsl`.
- `composite5` always runs. When TAA and FXAA are both off, it discards every fragment except texel (0, 0). That fragment writes the exposure state image. The pass reads and writes nothing else. When EXPOSURE_MODE is also 0, the pass is an empty full screen pass.
- There is no separate exposure program. `include/post/exposure.glsl` holds the exposure code. `composite4` calls it to apply the gain. `composite5` calls it to update the state. A second writer of colortex5 would force a full copy of the history buffer, because Iris flips a buffer on every pass that writes it.

## Exposure

The switch is `EXPOSURE_MODE`: 0 is fixed plus floor, 1 is adaptive. The default is 0. The adaptive state is in the `exposurestate` image (see ARCHITECTURE.md).

**Measure** (`exposure_measure`): 20 x 12 = 240 `texelFetch` taps of colortex0 across the frame. A golden ratio offset shifts the taps every frame. The center weight is mild: `exp(-2 d^2)`. The luma of each tap is clamped at 4.0 (highlight rejection). The result is `avg = 0.5 * arith + 0.5 * geo`. `arith` is the arithmetic mean. `geo` is the geometric mean (the log mean). The single pixel (0, 0) of `composite5` runs the measure.

**Target:** `gain = clamp(0.205 / avg, 0.80, max_gain)`.
- `day_w = smoothstep(-0.12, 0.20, sin(2 pi sunAngle))`. Outside the Overworld it is 1.0.
- `open_max = mix(EXPOSURE_NIGHT_GAIN, 1.35, day_w)`. The default night gain is 2.3.
- `enclosed = 1 - smoothstep(0.15, 0.70, eyeBrightnessSmooth.y / 240)`.
- `max_gain = mix(open_max, max(open_max, 1.6), enclosed)`.

**Adaptation** works on the log2 gain: `k = 1 - exp(-dt / EXPOSURE_ADAPT_TIME)`. `dt = clamp(frameTime, 0, 0.25)` in seconds. `EXPOSURE_ADAPT_TIME = 0.8`. This is a time constant: the gain covers 63 percent of a step in 0.8 s. It is the same for up and down. At 200 FPS, `k` is about 0.006 for each frame. The 16 bit store resolves 1.2e-4 log2 units. Adaptation stalls only within about 0.02 stops of the target.

**State:** `rg` holds the 16 bit value of `(log2_gain + 4) / 8`, split over two 8 bit channels. `a = 1` means valid. `composite5` writes the state in frame N. `composite4` reads it in frame N + 1, so the state lags by one frame. When the state is not valid (alpha 0), the pass uses the target at once, with no smoothing. `composite4` then falls back to gain 1 plus the floor.

**Applied in `composite4`:** `c *= GRADE_EXPOSURE * 2^EXPOSURE_BIAS * adaptive_gain`.

**Fixed arm:** the pass reads no state. The gain is `GRADE_EXPOSURE * 2^EXPOSURE_BIAS`. It adds `exposure_floor`: `c += tint * a * exp(-luma(c) / (6a))`.
- `a = EXPOSURE_FLOOR * night * skyLight`
- `tint = (0.80, 0.95, 1.20)`
- `night = 1 - day_w`
- `skyLight = eyeBrightnessSmooth.y / 240`
- The default floor is 0.0025. On an otherwise black pixel, this gives about luma 17 of 255 after the 1/2.2 encode.

Neither arm changes `NIGHT_BRIGHTNESS`. The two effects stack.

## Tonemap and grade (composite4 order)

1. Exposure and floor (see above).
2. `grade_shade` (GRADE_SHADE, default 0):
   - `lit = smoothstep(0.02, 0.30, luma)`
   - The warm exemption is `warm = clamp((r - b) / (luma + 0.01), 0, 1)`.
   - `w = (1 - lit) * (1 - smoothstep(0.25, 0.80, warm)) * day_w * GRADE_SHADE`
   - `c = mix(c, coolHue * luma, w) * (1 - 0.10 w)`
   - `coolHue = (0.90, 0.98, 1.12) / luma`
   - A suggested value is 0.66. This is a cool shade grade in post only, because post has no sun visibility for each pixel.
3. `tonemap_apply` (needs `GRADE_FILM`, else it clamps):
   - `GRADE_CURVE 0` in the Overworld first applies a highlight shoulder: a peak above 1.6 approaches 3.7, so sunlit snow and other white blocks do not clip.
   - `GRADE_CURVE 0` (default): extended Reinhard with white point 4, a smoothstep toe blend `GRADE_TOE` and a highlight desaturation `GRADE_DESAT`.
   - `GRADE_CURVE 1` (film curve):
     1. Soften above luma 2 (`k = 0.5`).
     2. Desaturate by `smoothstep(1, 4, luma) * GRADE_DESAT`.
     3. Apply per channel `xa = x^1.45; y = xa / (xa^0.97 * 1.121794 + 0.315454)`. An input of 0.18 gives 0.2002. An input of 16 gives 1.0.
     4. Apply the toe: `mix(y, x, (1 - GRADE_TOE) * (1 - smoothstep(0, 0.1, luma)))`. This blends toward gamma below luma 0.1. At 0.1 the curve is within 1 percent of identity, so the blend is continuous.
   - A higher `GRADE_TOE` gives deeper darks in both curves.
4. `grade_compress` (GRADE_COMPRESS, default 0.6) works on the tonemapped linear color. It uses an HSV style `s = (max - min) / max` and `w = smoothstep(0.35, 0.85, luma)`. The cap is `mix(1.0, 0.42, w)`. The soft knee is at 0.6 of the cap with an exponential approach. The chroma scales about luma by `mix(1, s2 / s, GRADE_COMPRESS)`. Luma stays the same. This limits very saturated bright colors.
5. `grade_saturation` (GRADE_SATURATION, default 1.0, in `color.glsl`). Then `grade_vibrance` (`amt = 1 + (GRADE_VIBRANCE - 1) * (1 - s)`, default 1.0). There is no contrast control.
6. `linear_to_display`: `pow(1/2.2)` by default. With `GRADE_SRGB` it uses exact sRGB (`color.glsl`).
7. Dither: triangular (TPDF) blue noise. `composite4` adds it after `linear_to_display`, in every configuration.
   - The peak is 1 LSB (1/255) at display luma 0.45 and above.
   - The peak is 2 LSB at display luma 0.10 and below. A smoothstep blends the two.
   - It is the only dither in the pipeline. colortex2 is RGBA8, and TAA and FXAA read it. `composite5` adds no dither.

A film style option set is `GRADE_CURVE=1 GRADE_SHADE=0.66 GRADE_VIBRANCE=1.1 EXPOSURE_MODE=1`.

## TAA (TAA_ENABLED, default off)

`composite5` runs `taa_resolve` for each pixel:

- **Jitter.** Halton (2, 3), period 16. The sub pixel offset `taa_jitter_px(frame)` is in pixels. The pixel at uv shows the surface at `uv - jitter / res`. The resolve and `deferred2` use `taa_unjitter_uv`.
- **Reprojection.** Camera motion only. `rel` comes from depth with `gbufferProjectionInverse`. The previous position is `rel + cameraPosition - previousCameraPosition`. The shader projects it with `gbufferPreviousModelView` and `gbufferPreviousProjection`. Sky pixels (depth 1) skip the camera translation. The shader reads history at `uv_prev + jitter(frame - 1) / res`, so the jitter cancels exactly.
- **History fetch.** Catmull-Rom with 12 taps (corners dropped). It uses `texelFetch`, so it does not depend on the sampler filter.
- **Neighbourhood.** A 3x3 block of colortex2 gives the mean and sigma. The box is `mean +- 1.25 sigma`, limited to the min and max. The history is clipped toward the box center. Entities (flag 1) use 0.7 sigma.
- **Disocclusion.** The history alpha stores `log2(1 + distance) / 13`. The shader rejects the history when the stored value at the nearest texel differs from the expected value by 0.02 or more (about 20 percent of the distance), or when the stored value is 0.
- **Hand and entities.** The hand (flag 2, only where depth is below 1) has no history. Entities use a minimum blend of 0.35.
- **Blend.** `TAA_BLEND` (0.15) rises to 0.45 with screen space velocity (0.5 to 6 px). The luma weight is `w = b / (1 + luma)`, against flicker.
- **Output.** The history gets the unsharpened result. The shown image gets `TAA_SHARPEN` (0.15) times (result minus 3x3 mean), clamped to plus or minus 0.08.

**Off path.** When `TAA_ENABLED` is off, the jitter, the history, the flag passthrough and the display copy are gone. `AA_FXAA` works only when TAA is off. It runs `fxaa_lite`, an edge-only 3x3 blur on the display image.

## Jitter wiring

- **Gbuffers.** `gbuffers_opaque.glsl` and `gbuffers_translucent.glsl` include `/include/post/taa.glsl`. They add `gl_Position.xy += taa_jitter_ndc() * gl_Position.w;` under `#if !(GBUF_FLAGS & 2)`. The translucent program sets `GBUF_FLAGS` to 0 by default. `world*/gbuffers_hand_water.vsh` defines `GBUF_FLAGS 2`. For this reason, both hand programs have no jitter. When `TAA_ENABLED` is off, the added term is exactly zero. The sky and shadow programs have no jitter.
- **Deferred.** `deferred_lighting.glsl` rebuilds its positions from `taa_unjitter_uv`. Any later screen pass that rebuilds positions from depth must do the same.
- **Voxy.** `voxy.json` has no `taaOffset`, so LOD pixels have no jitter. The resolve still works, because it reprojects from the shared depth. `taa.glsl` compiles its jitter functions only outside `LOD_PATH`. No Voxy program includes it.
- **Uniforms.** `post_uniforms.glsl` declares its uniforms only under `STAGE_FRAGMENT` and `PASS_SCREEN`. No other file declares these names.
- **Temporal noise.** When `TAA_ENABLED` is off, `deferred_lighting.glsl` and `gbuffers_translucent.glsl` define `frameCounter` as 0 before they include `lighting/surface.glsl`. The shadow filter rotation then does not animate. The define comes after the `taa.glsl` include, so that include keeps the real uniform.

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

- A pass may read the previous contents of a buffer that it writes. The pack uses this for colortex5 and for the colortex2 neighbours.
- `const bool colortex5Clear = false` works only in the multi-line block comment form. If the pipeline cleared colortex5 every frame, TAA would see a history alpha of zero and show only the current frame.
- colortex0 is a floating point HDR target. The exposure measure and the film curve need values above 1.0.
- Iris does not add jitter to `gbufferProjection`. The pack must add it. If Iris added it, the unjitter would count it twice.
- The gbuffer flags survive in the colortex2 alpha. `composite4` copies them through only when TAA is on.
- Voxy depth is in the vanilla depth buffer (`combined_depth`), so LOD pixels reproject like terrain.

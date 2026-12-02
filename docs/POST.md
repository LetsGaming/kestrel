# Solane post pipeline: exposure, TAA, tonemap and grade

This file describes the passes after lighting: adaptive exposure, the film grade, temporal anti-aliasing (TAA) and the final encode.

## Pass list and buffers

> **Needs maintenance.** Update this table when a post pass reads or writes a different buffer, or when a pass changes its place.

| Order | Iris program | Source | Reads | Writes |
|---|---|---|---|---|
| 1 | `composite` | `composite_blend.glsl` | colortex0, colortex3, effect buffers (see ARCHITECTURE.md), depth | colortex0 (HDR) |
| 2 | `composite1` to `composite3` | `composite_bloom.glsl` | colortex0, colortex6, colortex7, colortex11 | colortex6 to colortex8 |
| 3 | `composite4` | `composite_grade.glsl` | colortex0, colortex6 to colortex8, image `exposurestate`, colortex2 alpha (TAA only) | colortex2: display encoded image, alpha keeps the gbuffer flags when TAA is on, alpha 1 otherwise |
| 4 | `composite5` | `composite_taa.glsl` | colortex0 (exposure measure), colortex2, colortex5, depthtex0 | colortex5 (history rgb plus depth code in alpha), colortex3 (image to show), image `exposurestate` |
| 5 | `final` | `final.glsl` | colortex3 when TAA or FXAA is on, else colortex2 | screen |

- TAA runs after the tonemap, in display encoded color. The input in colortex2 has 8 bit precision.
- The neighbourhood clamp works on the tonemapped image. This gives fewer fireflies and needs no HDR clamp tuning.
- Bloom runs before `composite4`. It has three levels, at 1/2, 1/8 and 1/32 of the screen (colortex6 to colortex8).
- colortex5 is the TAA history target. It is an RGBA16F target at full resolution with `colortex5Clear = false`. The directive is in `include/targets.glsl`. Iris reads it only in a multi-line comment block.
- `composite5` runs only when TAA, FXAA or adaptive exposure is on (`shaders.properties`). With adaptive exposure and no anti aliasing, it discards every fragment except texel (0, 0). That fragment writes the exposure state image. With all three off, no pass reads colortex3 or colortex5 after `composite4`, and `final` reads colortex2.
- There is no separate exposure program. `include/post/exposure.glsl` holds the exposure code. `composite4` calls it to apply the gain. `composite5` calls it to update the state. A second writer of colortex5 would force a full copy of the history buffer, because Iris flips a buffer on every pass that writes it.

## Exposure

The switch is `EXPOSURE_MODE`: 0 is fixed plus floor, 1 is adaptive. The constants (`EXPOSURE_*`) are at the top of `include/post/exposure.glsl`. The adaptive state is in the `exposurestate` image (see ARCHITECTURE.md).

**Measure** (`exposure_measure`): a grid of `texelFetch` taps of colortex0 across the frame, shifted every frame. The center weight is mild. The luma of each tap is clamped (`EXPOSURE_HIGHLIGHT_CLAMP`). The result is the mean of the arithmetic mean and the log mean. The single pixel (0, 0) of `composite5` runs the measure.

**Target:** `gain = clamp(EXPOSURE_TARGET / avg, EXPOSURE_MIN_GAIN, max_gain)`. `max_gain` moves between a day value and a night value with the sun height, and rises for enclosed places (low eye sky light).

**Adaptation** works on the log2 gain: `k = 1 - exp(-dt / time)`, with the clamped frame time as `dt`. The time constant is `UW_ADAPT_TIME`: `EXPOSURE_ADAPT_TIME`, longer under water with Calm Underwater. It is the same for up and down.

**State:** `rg` holds the log2 gain as a 16 bit value over the range `EXPOSURE_LOG_RANGE`, split over two 8 bit channels. `a = 1` means valid. `composite5` writes the state in frame N. `composite4` reads it in frame N + 1, so the state lags by one frame. When the state is not valid (alpha 0), the pass uses the target at once, with no smoothing. `composite4` then falls back to gain 1 plus the floor.

**Applied in `composite4`:** `c *= GRADE_EXPOSURE * uw_lift * adaptive_gain`. `uw_lift` is a small fixed gain under water (`UNDERWATER_VIS`).

**Fixed arm:** the pass reads no state. The gain is `GRADE_EXPOSURE * uw_lift`.

**Floor:** both arms add `exposure_floor` in the Overworld: a small cool lift of near black pixels at night under open sky (`EXPOSURE_FLOOR`).

Neither arm changes `NIGHT_BRIGHTNESS`. The two effects stack.

## Tonemap and grade (composite4 order)

1. Exposure and floor (see above).
2. `bloom_apply` adds the bloom levels.
3. `tonemap_apply`:
   - The Overworld first applies a highlight shoulder (`HI_KNEE`, `HI_LIMIT`), so sunlit snow and other white blocks do not clip.
   - Then extended Reinhard, a smoothstep toe blend `GRADE_TOE` (reduced at night in the Overworld) and a highlight desaturation `GRADE_DESAT`.
4. `grade_compress` (`GRADE_COMPRESS`) limits the chroma of very bright, saturated pink and red colors, such as cherry leaves. Luma stays the same.
5. `grade_saturation` (`GRADE_SATURATION`, in `color.glsl`), then `grade_vibrance` (`GRADE_VIBRANCE`, in `tonemap.glsl`). Rain lowers both boosts. There is no contrast control.
6. `linear_to_display`: a 2.2 gamma by default, exact sRGB with `GRADE_SRGB` (`color.glsl`).
7. Dither: triangular blue noise after `linear_to_display`, in every configuration. It is stronger in dark pixels. colortex2 is RGBA8 and TAA and FXAA read it, so it needs the dither here. With TAA the history averages it away, so `final` dithers the shown picture again.

## TAA (TAA_ENABLED)

`composite5` runs `taa_resolve` for each pixel:

- **Jitter.** Halton (2, 3), period 16. The sub pixel offset `taa_jitter_px(frame)` is in pixels. The pixel at uv shows the surface at `uv - jitter / res`. The resolve and `deferred2` use `taa_unjitter_uv`.
- **Reprojection.** Camera motion only. `rel` comes from depth with `gbufferProjectionInverse`. The previous position is `rel` plus the camera motion, taken from the integer and fraction parts of both camera positions (`cameraPositionInt`, `cameraPositionFract` and the previous pair), which stay exact far from the origin. The shader projects it with `gbufferPreviousModelView` and `gbufferPreviousProjection`. Sky pixels (depth 1) skip the camera translation. The shader reads history at `uv_prev + jitter(frame) / res`: the pixel position minus the motion. The history lives on the pixel grid and not on the jittered sample positions, so a static camera reads the same texel every frame. Reading at the jitter of the previous frame resampled the history at a new sub pixel offset each frame and let the shown picture move with the jitter.
- **History fetch.** Catmull-Rom with 12 taps (corners dropped). It uses `texelFetch`, so it does not depend on the sampler filter.
- **Neighbourhood.** A 3x3 block of colortex2 gives the mean and sigma. The box is the mean plus or minus a multiple of sigma, limited to the min and max. The history is clipped toward the box center. Entities use a tighter box.
- **Disocclusion.** The history alpha stores `log2(1 + distance) / 13`. The shader rejects the history when the stored value at the nearest texel differs from the expected value too much, or when the stored value is 0.
- **Hand and entities.** The hand (flag 2, only where depth is below 1) has no history. Entities use a higher minimum blend.
- **Blend.** `TAA_BLEND` rises with the screen space velocity. The luma weight is `w = b / (1 + luma)`, against flicker.
- **Output.** The history gets the unsharpened result. The shown image gets `TAA_SHARPEN` times (result minus 3x3 mean), with a clamp.

**Off path.** When `TAA_ENABLED` is off, the jitter, the history, the flag passthrough and the display copy are gone. `AA_FXAA` works only when TAA is off. It runs `fxaa_lite`, an edge-only 3x3 blur on the display image.

## Jitter wiring

- **Gbuffers.** `gbuffers_opaque.glsl`, `gbuffers_translucent.glsl`, `gbuffers_overlay.glsl` and `gbuffers_weather.glsl` include `/include/post/taa.glsl`. They add `gl_Position.xy += taa_jitter_ndc() * gl_Position.w;`. The opaque and translucent programs do this under `#if !(GBUF_FLAGS & 2)`, the overlay program skips the glint on the hand, and the weather program always adds it. The translucent program sets `GBUF_FLAGS` to 0 by default. `world*/gbuffers_hand_water.vsh` defines `GBUF_FLAGS 2`. For this reason, both hand programs have no jitter. When `TAA_ENABLED` is off, the added term is exactly zero. The sky and shadow programs have no jitter.
- **Deferred.** `deferred_lighting.glsl` rebuilds its positions from `taa_unjitter_uv`. Any later screen pass that rebuilds positions from depth must do the same.
- **Voxy.** `voxy.json` has no `taaOffset`, so LOD pixels have no jitter. The resolve still works, because it reprojects from the shared depth. `taa.glsl` compiles its jitter functions only outside `LOD_PATH`. No Voxy program includes it.
- **Uniforms.** `post_uniforms.glsl` declares its uniforms only under `STAGE_FRAGMENT` and `PASS_SCREEN`. No other file declares these names.
- **Temporal noise.** When `TAA_ENABLED` is off, `deferred_lighting.glsl` and the gbuffer programs define `frameCounter` as 0 before they include `lighting/surface.glsl`. The shadow filter rotation then does not animate. The define comes after the `taa.glsl` include, so that include keeps the real uniform.

## Options

`EDGE_SMOOTHING` (it derives `AA_FXAA` and `TAA_ENABLED` in `settings.glsl`), `EXPOSURE_MODE` and the `GRADE_*` options are in [tools/options.mjs](../tools/options.mjs). The values that are not options (`TAA_*`, `GRADE_TOE`, `GRADE_DESAT`, `GRADE_COMPRESS`, `EXPOSURE_ADAPT_TIME`) are fixed defines in `shaders/settings.glsl`. The `EXPOSURE_*` constants are in `include/post/exposure.glsl`.

## Assumptions

- A pass may read the previous contents of a buffer that it writes. The pack uses this for colortex5 and for the colortex2 neighbours.
- `const bool colortex5Clear = false` works only in the multi-line block comment form. If the pipeline cleared colortex5 every frame, TAA would see a history alpha of zero and show only the current frame.
- colortex0 is a floating point HDR target. The exposure measure and the film curve need values above 1.0.
- Iris does not add jitter to `gbufferProjection`. The pack must add it. If Iris added it, the unjitter would count it twice.
- The gbuffer flags survive in the colortex2 alpha. `composite4` copies them through only when TAA is on.
- Voxy depth is in the vanilla depth buffer (`combined_depth`), so LOD pixels reproject like terrain.

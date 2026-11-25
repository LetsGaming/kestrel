# Glossary

This file defines the terms a reader of the KESTREL code needs: pack terms, buffer names and shader concepts.

## Program structure

- **Thin stage file**: a few-line `.vsh`, `.fsh`, `.csh` or Voxy wrapper in `shaders/world0`, `world-1` or `world1`. It defines `DIMENSION` (0, -1, 1), `STAGE_VERTEX` or `STAGE_FRAGMENT` and per program switches, then includes the shared source in `shaders/program/`.
- **Stage macros**: `STAGE_VERTEX` and `STAGE_FRAGMENT` select the half of a shared program file. `PASS_SCREEN` declares the full-screen sampler set (colortex0 to 3, depthtex0 and 1).
- **Const directive comments**: `/* const int colortex1Format = RGBA8; */` lines in `include/targets.glsl`. Iris reads formats and clear settings from these comments, only in a multi-line block.
- **Camera-relative world position**: a position in world axes with the camera at the origin (view position times the inverse view matrix). Fog distance and view direction use it, so no large coordinates are needed.
- **Sky discard programs**: the sky, sun, moon, cloud, glint and damage-overlay gbuffer programs. They discard every fragment, because `deferred2` draws the sky itself from the view direction.

## Presets

- **Preset (profile)**: the ordered presets Low (Low-end PC), Lean (Fast), Balanced, High (Quality) and Ultra. Each `profile.*` line in `shaders.properties` lists option values.
- **PROFILE_ID**: a hidden option (0 Low, 1 Lean, 2 Balanced, 3 High, 4 Ultra) that marks the active preset.

## Buffers and gbuffer

- **colortex0 to colortex15**: render targets. See the buffer table in ARCHITECTURE.md.
- **Gbuffer encoding**: colortex1 RGBA8 holds the octahedral world-space normal (x, y), block light and sky light. colortex2 RGBA8 holds the albedo (sRGB) and the flags byte in alpha. `encode_gbuffer` writes them and `decode_gbuffer` reads them in `include/gbuffer.glsl`.
- **Flag bits**: the 8 bits of the flags byte: 1 entity, 2 hand, 4 emissive, 8 foliage, 16 lod, 32 free, 64 metal, 128 emitter.
- **LOD flag**: flag bit 16, set by the Voxy opaque program so that `deferred2` can treat LOD pixels differently (sky light fallback instead of shadow maps, no AO).
- **LDR output target**: `composite4` writes the tonemapped, encoded and dithered image into colortex2, and `final` copies it. The dither therefore survives in an 8 bit buffer.
- **Exposure state**: the 1x1 image `exposurestate`. Red and green hold the log2 adaptive gain as a 16 bit value, alpha 1 marks it valid.
- **History alpha (depth code)**: the alpha of colortex5, `log2(1 + distance) / 13` of the pixel. TAA uses it to reject history after a disocclusion. 0 means no valid history.

## Lighting and sky

- **Shadow distortion**: the radial remap `xy / (|xy| * (1 - k) + k)` applied to shadow clip xy in the shadow vertex shader and in the receiver. With k = 0.3 it gives about 3.3 times more texels near the camera and 3.3 times fewer at the rim. The texel size formula in `include/lighting/shadow.glsl` is the inverse, used for bias.
- **Shadow fade**: the smoothstep from `SHADOW_FADE_START` percent of the shadow distance to about one chunk inside the map border. There `shadow_visibility` blends from the shadow lookup to the sky light fallback, so no shadow edge shows.
- **Shadow fallback**: `smoothstep(0.55, 0.95, sky light)`. It applies in the fade zone, to LOD pixels and where no shadow map exists.
- **Hue field**: the 128 x 64 x 128 RGBA8 3D image `lightfield`. rgb is the max-normalized color of the light that reaches a voxel. Alpha is how much of the light level is left (0 to 1). It carries color only. Brightness comes from the vanilla block light value through KESTREL's own curve.
- **Voxel code**: one byte per voxel in the `lightvoxel` image, written by the shadow vertex stage each frame: 0 empty, 1 to 34 table emitter, 65 to 79 generic emitter, 255 opaque.
- **Torus addressing**: a world cell lives at image index `cell & (127, 63, 127)`. The volume follows the player by whole blocks without copying.
- **Red-black update (half rate)**: each compute dispatch updates only the voxels whose world cell coordinate sum has one parity. Neighbors are never written in the same dispatch, so the update needs no second image. Half rate runs one parity per frame. Full rate runs both.
- **Transmittance fog (HAZE_KEEP_COLOR)**: distance fog that multiplies terrain color by a per channel factor `T` (blue is lost faster than red) and adds sky colored in-scatter. Far terrain keeps its hue. HAZE_KEEP_COLOR 0 switches back to a blend toward the sky color.
- **Horizon fog (LOD_RANGE_HINT)**: the only part of the fog that goes fully to the sky color. It acts on the last part of the far terrain range, so the end of loaded terrain is never a visible line. The range is set by hand because no uniform gives the Voxy range.
- **Cloud buffer**: colortex9, the half resolution cloud march result with its own history, written by `deferred1`.
- **Cloud shadow map**: the 256 x 256 map in colortex13 written by `prepare`.

## Post

- **Highlight rejection**: clamping luma at 4 before the exposure measure, so a few very bright pixels (torches, the sun disc) cannot darken the whole frame.
- **Jitter**: the sub pixel offset of the projection per frame (Halton 2, 3, period 16). It is added in the gbuffers vertex stage and removed again when positions are rebuilt from depth.
- **labPBR**: a resource pack format for extra material textures next to the color texture. The `_n` texture holds normal xy, ambient occlusion and height. The `_s` texture holds smoothness, F0 or metal id, porosity and emission. KESTREL reads it behind `COMPAT_LABPBR`.
- **TPDF dither**: triangular probability density blue noise added in `composite4` before the 8 bit store.

## Underwater

- **Underwater direction map**: the fixed 256 by 64 maps in colortex14 and colortex15, written by `deferred5` when `UNDERWATER_MIRROR` is 3. It stores scene color with a confidence and the hit depth below the eye, indexed by view direction. The underwater surface mirror reads it.

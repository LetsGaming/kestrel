# Glossary

This file defines the terms that a reader of the KESTREL code needs: pack terms, buffer names and shader concepts.

## Program structure

- **Thin stage file**: a `.vsh`, `.fsh`, `.csh` or Voxy wrapper file of a few lines in `shaders/world0`, `world-1` or `world1`. It defines `DIMENSION` (0, -1 or 1), `STAGE_VERTEX` or `STAGE_FRAGMENT`, and the switches for its program. Then it includes the shared source in `shaders/program/`.
- **Stage macros**: `STAGE_VERTEX` and `STAGE_FRAGMENT` select one half of a shared program file. `PASS_SCREEN` declares the full-screen samplers (colortex0 to 3, depthtex0 and 1).
- **Const directive comments**: lines such as `/* const int colortex1Format = RGBA8; */` in `include/targets.glsl`. Iris reads formats and clear settings from them. It reads them only in a multi-line comment block.
- **Camera-relative world position**: a position in world axes with the camera at the origin. You get it from the view position times the inverse view matrix. Fog distance and view direction use it. This avoids large coordinates.
- **Sky discard programs**: the gbuffer programs for the sky, sun, moon, clouds, glint and damage overlay. They discard every fragment, because `deferred2` draws the sky from the view direction.

## Presets

- **Preset (profile)**: one of the ordered presets Low (Low-end PC), Lean (Fast), Balanced, High (Quality) and Ultra. Each `profile.*` line in `shaders.properties` lists the option values of one preset.
- **PROFILE_ID**: a hidden option that marks the active preset: 0 Low, 1 Lean, 2 Balanced, 3 High, 4 Ultra.

## Buffers and gbuffer

- **colortex0 to colortex15**: the render targets. See the buffer table in ARCHITECTURE.md.
- **Gbuffer encoding**: colortex1 (RGBA8) holds the octahedral world-space normal (x, y), block light and sky light. colortex2 (RGBA8) holds the albedo (sRGB) and the flags byte in alpha. `encode_gbuffer` and `decode_gbuffer` in `include/gbuffer.glsl` write and read them.
- **Flag bits**: the 8 bits of the flags byte. 1 entity, 2 hand, 4 emissive, 8 foliage, 16 LOD, 32 free, 64 metal, 128 emitter.
- **LOD flag**: flag bit 16. The Voxy opaque program sets it. `deferred2` uses it to treat LOD pixels differently: sky light fallback instead of shadow maps, and no AO.
- **LDR output target**: `composite4` writes the tonemapped, encoded and dithered image into colortex2. `final` copies it. The dither survives because colortex2 has 8 bits.
- **Exposure state**: the 1x1 image `exposurestate`. Red and green hold the log2 adaptive gain as a 16 bit value. Alpha 1 marks the state as valid.
- **History alpha (depth code)**: the alpha of colortex5. It holds `log2(1 + distance) / 13` of the pixel. TAA uses it to reject history after a disocclusion. The value 0 means no valid history.

## Lighting and sky

- **Shadow distortion**: the radial remap `xy / (|xy| * (1 - k) + k)`. It applies to the shadow clip xy in the shadow vertex shader and in the receiver. With k = 0.3, the map has about 3.3 times more texels near the camera and 3.3 times fewer at the rim. The texel size formula in `include/lighting/shadow.glsl` is the inverse. It sets the bias.
- **Shadow fade**: a smoothstep. It starts at `SHADOW_FADE_START` percent of the shadow distance. It ends about one chunk inside the map border. In this zone, `shadow_visibility` blends from the shadow lookup to the sky light fallback. No shadow edge shows.
- **Shadow fallback**: `smoothstep(0.55, 0.95, sky light)`. It applies in the fade zone, to LOD pixels and where no shadow map exists.
- **Hue field**: the `lightfield` image (RGBA8, 3D, 128 x 64 x 128). The rgb value is the color of the light that reaches a voxel, normalized by its largest channel. Alpha is the part of the light level that is left (0 to 1). The image carries color only. The brightness comes from the vanilla block light value through the KESTREL curve.
- **Voxel code**: one byte for each voxel in the `lightvoxel` image. The shadow vertex stage writes it every frame. 0 is empty. 1 to 34 are table emitters. 65 to 79 are generic emitters. 255 is opaque.
- **Torus addressing**: a world cell lives at image index `cell & (127, 63, 127)`. The volume follows the player by whole blocks without a copy.
- **Red-black update (half rate)**: each compute dispatch updates only the voxels whose world cell coordinate sum has one parity. A dispatch never writes the neighbors of a voxel that it updates, so the update needs no second image. Half rate runs one parity each frame. Full rate runs both.
- **Transmittance fog (HAZE_KEEP_COLOR)**: distance fog that multiplies the terrain color by a factor `T` for each channel, and adds in-scatter in the sky color. Blue is lost faster than red, so far terrain keeps its hue. HAZE_KEEP_COLOR 0 switches back to a blend toward the sky color.
- **Horizon fog (LOD_RANGE_HINT)**: the only part of the fog that goes fully to the sky color. It acts on the last part of the far terrain range, so the end of loaded terrain is never a visible line. You set the range by hand, because no uniform gives the Voxy range.
- **Cloud buffer**: colortex9. `deferred1` writes the half resolution result of the cloud march and its own history.
- **Cloud shadow map**: the 256 x 256 map in colortex13. `prepare` writes it.

## Post

- **Highlight rejection**: a clamp of luma at 4 before the exposure measure. A few very bright pixels (torches, the sun disc) cannot darken the whole frame.
- **Jitter**: the sub pixel offset of the projection for each frame (Halton 2, 3, period 16). The gbuffers vertex stage adds it. The shaders remove it when they rebuild positions from depth.
- **labPBR**: a resource pack format with extra material textures next to the color texture. The `_n` texture holds normal xy, ambient occlusion and height. The `_s` texture holds smoothness, F0 or metal id, porosity and emission. KESTREL reads them with `COMPAT_LABPBR`.
- **TPDF dither**: triangular probability density blue noise. `composite4` adds it before the 8 bit store.

## Underwater

- **Underwater direction map**: the fixed 256 by 64 maps in colortex14 and colortex15. `deferred5` writes them when `UNDERWATER_MIRROR` is 3. The maps are indexed by view direction. Colortex14 holds scene color with a confidence value. Colortex15 holds the hit depth below the eye. The underwater surface mirror reads them.

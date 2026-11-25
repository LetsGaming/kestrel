# KESTREL colored block light

This file covers the voxel light field that tints block light, its compute passes, the light table and the options.

## Files

| File | Role |
|---|---|
| `shaders/block.properties` | Emitter ids 1 to 34 (the table index). Ids 35 to 99 are reserved, ids from 100 are free. |
| `shaders/item.properties` | Same ids for held items, so `heldItemId` indexes the table directly. |
| `shaders/include/lighting/lightfield.glsl` | Window constants, voxel codes, the color and level table, `lf_emitter`, `lf_item_color`. |
| `shaders/include/lighting/blocklight.glsl` | Own block light curve, hue field sampling, handheld term, `block_light` overloads. |
| `shaders/program/shadowcomp_light.glsl` | Compute pass (red-black flood fill). Thin files `world0/shadowcomp.csh` (phase 0) and `world0/shadowcomp1.csh` (phase 1). |
| `shaders/program/shadow.glsl` | `lf_voxelize` in the shadow vertex stage (only code under `LF_ACTIVE`). `shadow_solid.vsh` defines `LF_SOLID_WRITE`. The three shadow `.vsh` files moved from `#version 330 core` to `430 core` for image stores. The shadow output is unchanged. |
| `shaders/include/lighting/surface.glsl` | One line: `block_light(lm.x, n_world, rel, flags)`. |
| `shaders/shaders.properties`, `settings.glsl`, `lang/en_us.lang` | Options, profiles, screen, the two images and the feature flags. |

## Design

### Voxelization (shadow vertex stage)

Every vertex of the shadow pass computes its block center and writes one byte into `lightvoxel` (R8UI, 128 x 64 x 128, cleared every frame by the `clear` flag of the image line).

- Block center: `at_midBlock.xyz / 64` is a vertex to center offset of unknown sign in this Iris. The sign is derived from geometry: the vertex of an outward facing face lies on the outer side of the block center, so `dot(offset, vaNormal) > 0` means the offset is `vertex - center`. This is also correct for torches and other partial blocks.
- Codes: `mc_Entity.x` in 1 to 34 writes the table index. Only `shadow_solid` additionally writes 255 (opaque) when the vertex lies on a face that is at least 0.45 blocks from the block center along its normal (full cube faces, not fence posts or flowers). `shadow_cutout` and the fallback `shadow` write emitters only, so leaves, glass panes and plants never block light.
- Optional `LF_GENERIC_EMITTERS` (off) uses `at_midBlock.w` as a vanilla light level for blocks missing from the table. It is off by default.
- Range guard: only cells inside the window are written (the window is 64 blocks around the player horizontally, 32 vertically). The window radius equals the smallest shadow distance (Low, 64), so no preset has a shadow range shorter than the volume. Lights outside the shadow frustum or beyond `maxShadowRenderDistance` are not injected (see risk list).

### Hue field (compute)

`lightfield` is RGBA8: rgb is the max-normalized hue of the light, alpha is the remaining level (light level / 15, so a torch reaches `14 / 15`). The stored value is hue plus strength, not intensity.

- Torus addressing: a world cell lives at index `cell & (127, 63, 127)`. The window is `floor(cameraPosition) + [-64, 64)` in x and z, `[-32, 32)` in y. Moving the camera needs no copy; neighbors across the window border are skipped, so wrapped (stale) voxels are never read as neighbors. A newly entered voxel is recomputed from its neighbors before it is visible, because the update never reads the voxel's own old value.
- Update rule per voxel: `level = max(own emitter level, max over 6 neighbors (neighbor.a - dec))`, `dec = round(255 / COLORED_LIGHT_RANGE) / 255` (1/15 at range 15, the same falloff as vanilla). Hue is the average of the emitter and the neighbors that still carry light, weighted by `level^2`, then divided by its largest channel. Opaque voxels (code 255) store zero. Hue average instead of max selection gives soft blends where two colors meet.
- Spatial half rate without a second image: red-black update. A dispatch updates only voxels whose world cell coordinate sum has parity `(frameCounter + phase) & 1`. Neighbors always have the other parity, so nothing read is written in the same dispatch: no race, no ping-pong image, and the work is exactly half (each thread handles `x = 2 gx + ((parity + camsum + gy + gz) & 1)`, work groups 8 x 8 x 16 instead of 16 x 8 x 16). Half rate (Balanced) runs phase 0 only. Full rate (High) runs `shadowcomp` and `shadowcomp1`, one parity each, so every voxel updates every frame.
- Reach speed: one block per dispatch. Half rate: one block per frame (15 blocks in 15 frames, 0.25 s at 60 FPS, 0.075 s at 200 FPS). Full rate: two blocks per frame. Removing a light decays by two steps per voxel cycle (about 15 frames at half rate).
- Off: when `COLORED_LIGHT_ENABLE` is off, the compute files compile to an empty `main` with one work group, nothing is written or read, the shadow vertex code is not compiled, and `shaders.properties` does not require `CUSTOM_IMAGES` or `COMPUTE_SHADERS` and declares no image.

### Consumption (`block_light` in blocklight.glsl)

- Intensity: `1.6 * lm^2.4 * LIGHT_BLOCK_INTENSITY`, `lm = level / 15` straight from the vertex light. Same curve as before (zero at the last block of vanilla reach, no discontinuity), so turning colored light off does not change brightness.
- Hue: 8 `texelFetch` calls with manual trilinear weights and torus wrap, sampled at `rel + n * 0.55` (the normal offset keeps the sample in the air voxel in front of a wall). The weighted hue uses level as weight, so empty or opaque voxels do not pull the color to black. Blend weight `w = smoothstep(0.02, 0.2, level) * fade`.
- Tint: `mix(white, hue, COLORED_LIGHT_SATURATION)` (default 1.0), scaled so its luminance equals the warm default light (factor clamped 0.7 to 1.4): colors change hue, not brightness. Result `mix(warm default, tint, w)` times the curve.
- Edge fade: `e = max(|p| / (64, 32, 64))` with `p` the sample position relative to the window center; `fade = 1 - clamp((e - 0.5) * 2, 0, 1)^2`. The color is gone at the edge and surfaces get the warm default, so no edge is visible. Vertical 50 percent is 16 blocks, more than the light reach.
- Warm default (no field) is used for: LOD pixels (`GB_FLAG_LOD`, including all Voxy pixels, which cannot declare the sampler), the Nether and End, colored light off, and any vanilla emitter not in the table (the lightmap still lights it).
- Handheld: analytic term in every fragment program, independent of the field. Level `L - distance` through the same curve and the item's table color (unmapped items are warm), faced toward the player (`0.3 + 0.7 * dot`). No occlusion. It uses the same curve a placed torch gives (no jump when the torch is placed), and it also works in the Nether and End.

### Nether and End

There is no shadow pass in `world-1` and `world1` (a shadow pass costs about 0.85 ms even empty, see SHADOWS.md), so no vertex stage there can voxelize, and the shadowcomp dispatch needs a shadow program. Colored light is therefore Overworld only. The Nether and End use the warm default plus the handheld term. `LF_ACTIVE` requires `DIMENSION == 0`, so those dimensions never read the image.

## Light table

Colors are normalized by their largest channel in the compute pass. Levels are vanilla light levels (reach in blocks at range 15).

| Id | Blocks | Color (rgb) | Level |
|---|---|---|---|
| 1 | torch, wall torch | 1.00 0.62 0.30 | 14 |
| 2 | soul torch | 0.25 0.70 1.00 | 10 |
| 3 | lantern | 1.00 0.66 0.32 | 15 |
| 4 | soul lantern | 0.25 0.70 1.00 | 10 |
| 5 | lit campfire | 1.00 0.55 0.22 | 15 |
| 6 | lit soul campfire | 0.25 0.70 1.00 | 10 |
| 7 | fire | 1.00 0.50 0.15 | 15 |
| 8 | soul fire | 0.25 0.70 1.00 | 10 |
| 9 | lava, lava cauldron | 1.00 0.42 0.10 | 15 |
| 10 | glowstone | 1.00 0.78 0.40 | 15 |
| 11 | sea lantern | 0.60 0.88 1.00 | 15 |
| 12 | shroomlight | 1.00 0.58 0.26 | 15 |
| 13 | jack o lantern | 1.00 0.58 0.22 | 15 |
| 14 | lit redstone lamp | 1.00 0.70 0.42 | 15 |
| 15 to 18 | lit copper bulbs (plain, exposed, weathered, oxidized, waxed too) | 1.00 0.74 0.42 | 15, 12, 8, 4 |
| 19 | lit candles (all colors) | 1.00 0.68 0.34 | 6 |
| 20 | amethyst cluster, large amethyst bud | 0.72 0.45 1.00 | 5 |
| 21 | end rod | 0.92 0.88 1.00 | 14 |
| 22, 23, 24 | ochre, verdant, pearlescent froglight | 1.00 0.80 0.30, 0.40 1.00 0.45, 1.00 0.50 0.92 | 15 |
| 25 | beacon | 0.85 0.95 1.00 | 15 |
| 26 | crying obsidian | 0.55 0.22 1.00 | 10 |
| 27 | magma block | 1.00 0.32 0.06 | 3 |
| 28 | respawn anchor | 0.80 0.28 1.00 | 10 |
| 29 | nether portal | 0.60 0.28 0.95 | 11 |
| 30 | conduit | 0.45 0.85 1.00 | 15 |
| 31 | enchanting table | 0.55 0.55 1.00 | 7 |
| 32 | ender chest | 0.25 0.85 0.70 | 7 |
| 33 | lit redstone torch | 1.00 0.22 0.12 | 7 |
| 34 | lit furnace, blast furnace, smoker | 1.00 0.55 0.20 | 13 |

Approximations: candles use a fixed level 6 (vanilla 3 per candle), amethyst buds and sculk blocks, glow lichen, sea pickles and respawn anchor charge states are not distinguished or not listed.

## Options

| Define | Default | Values | Profiles |
|---|---|---|---|
| COLORED_LIGHT_ENABLE | on | switch | Low off, Lean off, Balanced on, High on, Ultra on |
| COLORED_LIGHT_SATURATION | 1.0 | 0.5 0.7 0.85 1.0 1.2 | all 1.0 |
| COLORED_LIGHT_RANGE | 15 | 8 10 12 15 (blocks) | all 15 |
| COLORED_LIGHT_DISTANCE | 48 | 32 48 64 (blocks) | the color fades to warm light at this distance; Low to Balanced 48, High and Ultra 64 |
| COLORED_LIGHT_QUALITY | 0 | 0 half rate, 1 full rate | Balanced 0, High 1, Ultra 0 |

The volume is 128 x 64 x 128 in every preset (the masks assume powers of two). Range below 15 shortens how far the color spreads (it blends back to warm), never the brightness.

### Feature flags

`iris.features.required` is inside `#ifdef COLORED_LIGHT_ENABLE` in `shaders.properties`, the same preprocessing that `shadowEntities` already uses. With colored light off, the pack does not require the features and loads on GPUs and Iris builds without them. If Iris ignores the conditional, the line is always present. An unused required feature costs nothing at run time. The only effect is that the pack refuses to load where custom images or compute are unsupported.
## Iris interfaces used

- Custom images and compute need `iris.features.required = CUSTOM_IMAGES COMPUTE_SHADERS`.
- Image line syntax: `image.NAME = sampler format internal type clear relative w h d`, with `RGBA RGBA8 UNSIGNED_BYTE` and `layout(rgba8) uniform image3D` in a `#version 430` `shadowcomp.csh` with `const ivec3 workGroups`.
- Shadow files exist only in `world0`.
- Voxy programs cannot declare the listed uniforms.
- `colortexNFormat` directives take effect only in a multi-line comment block.

## Cost

The flood fill compute pass runs at half rate by default. The voxelization stores run inside the shadow pass. The deferred lighting pass pays 8 `texelFetch` calls plus ALU on every lit pixel. Turning colored light off removes the fetches, the stores and the compute work.

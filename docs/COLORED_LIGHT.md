# KESTREL colored block light

This file describes the voxel light field that tints block light. It covers the compute passes, the light table and the options.

## Files

| File | Role |
|---|---|
| `shaders/block.properties` | Emitter ids 1 to 42 (the table index). Ids 43 to 99 are reserved. Ids from 100 are free. |
| `shaders/item.properties` | The same ids for held items, so `heldItemId` indexes the table directly. |
| `shaders/include/lighting/lightfield.glsl` | Window constants, voxel codes, the color and level table, `lf_emitter` and `lf_item_color`. |
| `shaders/include/lighting/blocklight.glsl` | Block light curve, hue field sampling, handheld term and the `block_light` overloads. |
| `shaders/program/shadowcomp_light.glsl` | Compute pass (red-black flood fill). The thin files are `world0/shadowcomp.csh` (phase 0) and `world0/shadowcomp1.csh` (phase 1). |
| `shaders/program/shadow.glsl` | `lf_voxelize` in the shadow vertex stage. This is the only code under `LF_ACTIVE`. `shadow_solid.vsh` defines `LF_SOLID_WRITE`. The three shadow `.vsh` files use `#version 430 core` for image stores. The shadow output is the same as without colored light. |
| `shaders/include/lighting/surface.glsl` | One line: `block_light(lm.x, n_world, rel, flags)`. |
| `shaders/shaders.properties`, `settings.glsl`, `lang/en_us.lang` | Options, profiles, screen, the two images and the feature flags. |

## Design

### Voxelization (shadow vertex stage)

Each vertex of the shadow pass computes its block center. It writes one byte into `lightvoxel`. This image is R8UI, 128 x 64 x 128. The `clear` flag of the image line clears it every frame.

- **Block center.** `at_midBlock.xyz / 64` is an offset between the vertex and the block center. The sign of the offset is unknown in this Iris. The shader finds the sign from the geometry. The vertex of an outward facing face lies on the outer side of the block center. So `dot(offset, vaNormal) > 0` means that the offset is `vertex - center`. This also works for torches and other partial blocks.
- **Codes.** When `mc_Entity.x` is 1 to `LF_VOXEL_MAX`, the vertex writes the table index. `LF_VOXEL_MAX` is 43, or 40 when `COLORED_LIGHT_REDSTONE_WIRE` is off (ids 41 to 43 are the redstone block and the powered redstone wire). Only `shadow_solid` also writes 255 (opaque). It does this when the vertex is on a face that is at least 0.45 blocks from the block center along its normal. That means full cube faces, not fence posts or flowers. `shadow_cutout` and the fallback `shadow` write emitters only. Leaves, glass panes and plants never block light.
- **Generic emitters.** `LF_GENERIC_EMITTERS` is off by default. When on, it uses `at_midBlock.w` as a vanilla light level for blocks that are not in the table.
- **Range guard.** The shader writes only cells inside the window. The window reaches 64 blocks around the player horizontally and 32 blocks vertically. The window radius equals the smallest shadow distance (Low, 64). So no preset has a shadow range shorter than the volume. The shader does not inject lights outside the shadow frustum or beyond `maxShadowRenderDistance`.

### Hue field (compute)

`lightfield` is RGBA8. The rgb value is the hue of the light, normalized by its largest channel. The alpha value is the remaining level: light level / 15. The emitter level is the table level plus a boost (see Light table). A torch reaches `15 / 15`. The image stores hue and strength, not intensity.

- **Torus addressing.** A world cell lives at index `cell & (127, 63, 127)`. The window is `floor(cameraPosition) + [-64, 64)` in x and z, and `[-32, 32)` in y. A camera move needs no copy. The update skips neighbors across the window border, so it never reads a wrapped (stale) voxel as a neighbor. A voxel that enters the window is recomputed from its neighbors before it becomes visible. The update never reads the old value of the voxel itself.
- **Update rule.** For each voxel: `level = max(own emitter level, max over 6 neighbors (neighbor.a - dec))`. `dec = round(255 / COLORED_LIGHT_RANGE) / 255`. At range 15, `dec` is 1/15, the same falloff as vanilla. The hue is a weighted average of the emitter and the neighbors that still carry light. The weight of a candidate is `exp(14 * (level - highest level))`, a softmax: the strongest light dominates and equal lights mix. The result is divided by its largest channel. Opaque voxels (code 255) store zero. The soft weights give smooth blends where two colors meet. A max selection would not.
- **Half rate without a second image.** The pass uses a red-black update. A dispatch updates only the voxels whose world cell coordinate sum has parity `(frameCounter + phase) & 1`. Neighbors always have the other parity. So a dispatch never reads a value that it also writes. There is no race and no ping-pong image. The work is exactly half. Each thread handles `x = 2 gx + ((parity + camsum + gy + gz) & 1)`. The work groups are 8 x 8 x 16, not 16 x 8 x 16.
  - Half rate (Balanced) runs phase 0 only.
  - Full rate (High) runs `shadowcomp` and `shadowcomp1`, one parity each. Every voxel updates every frame.
- **Reach speed.** Light spreads one block per dispatch. At half rate this is one block per frame: 15 blocks in 15 frames. That takes 0.25 s at 60 FPS and 0.075 s at 200 FPS. At full rate, light spreads two blocks per frame. When you remove a light, the value decays by two steps per voxel cycle. At half rate, this takes about 15 frames.
- **Off.** When `COLORED_LIGHT_ENABLE` is off:
  - The compute files compile to an empty `main` with one work group.
  - The compute files read and write nothing.
  - The shadow vertex code is not compiled.
  - `shaders.properties` does not require `CUSTOM_IMAGES` or `COMPUTE_SHADERS`, and it declares no image.

### Consumption (`block_light` in blocklight.glsl)

- **Intensity.** The warm curve is `1.6 * lm^2.4 * LIGHT_BLOCK_INTENSITY`, with `lm = level / 15` straight from the vertex light. The colored curve is `2.2 * l^3.6 * LIGHT_BLOCK_INTENSITY`, where `l = max(lm, field level)`. The pixel gets `mix(warm, colored, w)`.
- **Level boost.** The compute pass adds a boost to the table level of an emitter. The boost is 3 levels for table levels of 8 or more. Below level 8 it grows to 4.5 levels at level 7: `3 + 1.5 * clamp((level - 3) / 4, 0, 1)`. The boost keeps weak colored lights (redstone torch, candles, magma, weak copper bulbs) visible against the steep colored curve. Levels of 15 stay at 15.
- **Hue.** The shader uses 8 `texelFetch` calls with manual trilinear weights and torus wrap. It samples at `rel + n * 0.55`. The normal offset keeps the sample in the air voxel in front of a wall. The field level weights the hue, so empty or opaque voxels do not pull the color to black. The blend weight is `w = clamp(3 * weighted level sum, 0, 1) * fade`.
- **Where the field is read.** A pixel reads the field when its vanilla block light is above 0.02. With `COLORED_LIGHT_REDSTONE_WIRE` on, pixels with sky light below 0.5 read it too, and so does any pixel whose own cell in the field holds light (`lf_near`, one `texelFetch`). Redstone blocks and wire give no vanilla light, so without this they would show nothing under open sky.
- **Tint.** `mix(white, hue, COLORED_LIGHT_SATURATION)`. The default saturation is 1.0. The tint is scaled so that its luminance moves toward the luminance of the warm default light: the scale factor is clamped to 0.7 to 1.4 and applied at 35 percent. Colors change hue, not brightness.
- **Distance fade.** `t = clamp((|p| / COLORED_LIGHT_DISTANCE - 0.6) / 0.4, 0, 1)`, where `p` is the sample position relative to the camera. `fade = 1 - smoothstep(t)`. The color fades to the warm default between 60 and 100 percent of the distance, so the edge is not visible.
- **Warm default (no field).** The shader uses the warm default in these cases:
  - LOD pixels (`GB_FLAG_LOD`). This includes all Voxy pixels, because they cannot declare the sampler.
  - The Nether and the End.
  - Colored light is off.
  - A vanilla emitter that is not in the table. The lightmap still lights it.
- **Handheld.** An analytic term in every fragment program. It does not depend on the field. The level is `L - distance`. It uses the same curve and the table color of the item. Items that are not in the table are warm. The light faces the player (`0.3 + 0.7 * dot`). It has no occlusion. The curve is the same as for a placed torch, so the light does not jump when you place the torch. It also works in the Nether and the End.

### Nether and End

`world-1` and `world1` have no shadow pass. A shadow pass costs about 0.85 ms even when empty (see SHADOWS.md). Without a shadow program, no vertex stage can voxelize, and the `shadowcomp` dispatch cannot run. For this reason colored light works in the Overworld only. The Nether and the End use the warm default and the handheld term. `LF_ACTIVE` requires `DIMENSION == 0`, so those dimensions never read the image.

## Light table

The compute pass normalizes each color by its largest channel. The levels are vanilla light levels. They give the reach in blocks at range 15.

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
| 14 | lit redstone lamp | 1.00 0.62 0.30 (the warm default) | 15 |
| 15 to 18 | lit copper bulbs (unoxidized, exposed, weathered, oxidized, waxed too) | 1.00 0.60 0.28, 1.00 0.66 0.30, 0.98 0.72 0.33, 0.92 0.76 0.40 | 15, 12, 8, 4 |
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
| 35 | lit redstone ore, lit deepslate redstone ore | 1.00 0.26 0.14 | 9 |
| 36 | copper torch, copper wall torch | 0.97 0.74 0.38 | 14 |
| 37 to 40 | copper lantern (unoxidized, exposed, weathered, oxidized, waxed too) | same tints as the copper bulbs | 15 |
| 41 | redstone block (a pack effect, vanilla gives no light) | 1.00 0.07 0.04 | 11 |
| 42 | powered redstone wire, power 8 to 15 | 1.00 0.10 0.05 | 9 |
| 43 | powered redstone wire, power 1 to 7 | 1.00 0.10 0.05 | 6 |

The levels are the table levels before the boost. The copper tints stay close to the warm default and only lean a little toward the stage hue (warm orange, amber, light gold, pale gold), so every stage still reads as a warm light and the stages differ only slightly. Vanilla redstone wire gives no light, so the wire glow is a pack effect only.

The table is approximate in these points:

- Candles use a fixed level of 6. Vanilla uses 3 for each candle.
- The table does not list sculk blocks, glow lichen, sea pickles and other weak vanilla lights.
- The table does not tell small amethyst buds apart from other amethyst blocks.
- The table does not tell the charge states of the respawn anchor apart.

## Options

| Define | Default | Values | Profiles |
|---|---|---|---|
| COLORED_LIGHT_ENABLE | on | switch | Low off, Lean off, Balanced on, High on, Ultra on |
| COLORED_LIGHT_SATURATION | 1.0 | 0.5 0.7 0.85 1.0 1.2 | all 1.0 |
| COLORED_LIGHT_RANGE | 15 | 8 10 12 15 (blocks) | all 15 |
| COLORED_LIGHT_DISTANCE | 48 | 32 48 64 (blocks) | the color fades to warm light at this distance; Low to Balanced 48, High and Ultra 64 |
| COLORED_LIGHT_QUALITY | 0 | 0 half rate, 1 full rate | Balanced 0, High 1, Ultra 1 |
| LIGHT_SHADOWS | 0 | switch | High and Ultra on |
| COLORED_LIGHT_REDSTONE_WIRE | 1 | switch | all on |

The volume is 128 x 64 x 128 in every preset. The masks assume powers of two. A range below 15 shortens how far the color spreads. The color blends back to warm. The range never changes the brightness.

### Feature flags

In `shaders.properties`, `iris.features.required` is inside `#ifdef COLORED_LIGHT_ENABLE`. This is the same preprocessing that `shadowEntities` uses. When colored light is off, the pack does not require the features. It loads on GPUs and Iris builds that do not have them. If Iris ignores the conditional, the line is always present. An unused required feature costs nothing at run time. The only effect is that the pack refuses to load where custom images or compute are not supported.

## Iris interfaces used

- Custom images and compute need `iris.features.required = CUSTOM_IMAGES COMPUTE_SHADERS`.
- The image line syntax is `image.NAME = sampler format internal type clear relative w h d`. The pack uses `RGBA RGBA8 UNSIGNED_BYTE` and `layout(rgba8) uniform image3D`. The compute file is a `#version 430` `shadowcomp.csh` with `const ivec3 workGroups`.
- Shadow files exist only in `world0`.
- Voxy programs cannot declare the listed uniforms.
- `colortexNFormat` directives work only in a multi-line comment block.

## Cost

- The flood fill compute pass runs at half rate by default.
- The voxelization stores run inside the shadow pass. Every vertex of an emitter block stores one byte. Powered redstone wire adds stores for every powered wire block in range, about as many as a torch per block.
- With redstone wire glow on, dark pixels (sky light below 0.5) also read the field, and every other pixel without vanilla block light makes one lookup to find whether an emitter reaches it.
- The deferred lighting pass pays 8 `texelFetch` calls plus ALU work on every lit pixel.
- When you turn colored light off, the fetches, the stores and the compute work stop.

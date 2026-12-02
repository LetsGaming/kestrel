# Solane colored block light

This file describes the voxel light field that tints block light. It covers the compute passes, the light table and the options.

## Files

| File | Role |
|---|---|
| `shaders/block.properties` | Emitter block ids. The first ids are the index into the light table. The comments name each id. |
| `shaders/item.properties` | The same ids for held items, so `heldItemId` indexes the table directly. |
| `shaders/include/lighting/lightfield.glsl` | Window constants, voxel codes, the color and level table, `lf_emitter` and `lf_item_color`. |
| `shaders/include/lighting/blocklight.glsl` | Block light curves, hue field sampling, handheld term and the `block_light` overloads. |
| `shaders/program/shadowcomp_light.glsl` | Compute pass (red-black flood fill). The thin files are `world0/shadowcomp.csh` (phase 0) and `world0/shadowcomp1.csh` (phase 1). |
| `shaders/program/shadow.glsl` | `lf_voxelize` in the shadow vertex stage. `shadow_solid.vsh` defines `LF_SOLID_WRITE`. |
| `shaders/shaders.properties` | The required features, the images and the program switches. |

The window size and the files that repeat it are in [ARCHITECTURE.md](ARCHITECTURE.md#lightfield-window-size).

## Design

### Voxelization (shadow vertex stage)

Each vertex of the shadow pass computes its block center and writes one byte into `lightvoxel`. The image line in `shaders.properties` clears it every frame.

- **Block center.** `at_midBlock.xyz / 64` is the offset from the vertex to the block center.
- **Codes.** An emitter vertex writes its table index (up to `LF_VOXEL_MAX`). Only `shadow_solid` also writes the opaque code, and only for full cube faces, one store per quad. A face counts as full when its corner lies at the block edges and its texture is about square, so slab sides and fence post tops do not count. For this reason leaves, glass panes and plants never block light.
- **Block entities.** Conduits and ender chests have no chunk geometry. `shadowLightBlockEntities` puts their models into the shadow pass, and `lf_voxelize_block_entity` writes their code. They cast no shadow unless `SHADOW_BLOCK_ENTITIES` is on.
- **Range guard.** The shader writes only cells inside the window and near `COLORED_LIGHT_DISTANCE`. Lights outside the shadow pass are not injected.

### Hue field (compute)

`lightfield` is RGBA8. The rgb value is the hue of the light, normalized by its largest channel. The alpha value is the remaining level (light level / 15). The image stores hue and strength, not intensity.

- **Torus addressing.** A world cell lives at index `cell & LF_MASK`. A camera move needs no copy. The update skips neighbors across the window border, so it never reads a wrapped voxel as a neighbor. Voxels beyond `COLORED_LIGHT_DISTANCE` are set to zero.
- **Update rule.** The level of a voxel is the maximum of its own emitter level and of each neighbor level minus one step. The step follows `COLORED_LIGHT_RANGE`. The hue is a weighted average of the candidates with a softmax weight (`LF_BLEND_SHARPNESS`): the strongest light dominates and equal lights mix. Opaque voxels store zero.
- **Slow fade.** The shadow pass can skip a chunk for a few frames. A voxel that is a local maximum therefore fades by `LF_HOLD_RATE` times the frame time for each update instead of dropping at once, so the fade takes the same time at every frame rate.
- **Half rate without a second image.** The pass uses a red-black update. A dispatch updates only the voxels of one world cell parity. Neighbors always have the other parity, so there is no race and no second image. Half rate runs `shadowcomp` only. Full rate (`COLORED_LIGHT_QUALITY`) also runs `shadowcomp1`, one parity each.
- **Reach speed.** Light spreads one block per dispatch. The speed in seconds therefore depends on the frame rate.
- **Off.** When `COLORED_LIGHT_ENABLE` is off, `shaders.properties` disables the compute programs, and the voxelization code is not compiled. The images stay declared.

### Consumption (`block_light`)

- **Intensity.** `block_light_curve` is the warm curve and `lf_curve` is the colored curve. The colored curve is steeper. The pixel blends between them with the hue weight.
- **Level boost.** `lf_emitter` adds a boost to the table level (`LF_BOOST_BASE`, `LF_BOOST_WEAK`). Weak colored lights, such as the redstone torch, stay visible against the steep curve.
- **Hue.** The shader uses 8 `texelFetch` calls with manual trilinear weights and torus wrap. It samples a little along the normal, so the sample sits in the air voxel in front of a wall. Empty and opaque voxels do not pull the color to black.
- **Where the field is read.** A pixel reads the field when it has vanilla block light. With `COLORED_LIGHT_REDSTONE_WIRE` on, pixels with low sky light and pixels near an emitter in the field read it too, because redstone gives no vanilla light.
- **Tint.** `lf_tint` applies `COLORED_LIGHT_SATURATION` and keeps the luminance close to the warm default. Colors change hue, not brightness.
- **Distance fade.** The color fades to the warm default over the outer part of `COLORED_LIGHT_DISTANCE`, so no edge shows.
- **Warm default.** The shader uses it for LOD pixels (all Voxy pixels, which cannot declare the sampler), in the Nether and the End, when colored light is off, and for emitters that are not in the table.
- **Handheld.** `lf_hand_light` is an analytic point light at the player (`HELD_LIGHT`). It does not depend on the field. It has no shadows. Its reach follows the light level of the item, and its color is the table color of the item.

### Nether and End

`world-1` and `world1` have no shadow pass, because an empty shadow pass still costs time (see [SHADOWS.md](SHADOWS.md)). Without it, nothing can voxelize and the compute dispatch cannot run. Colored light therefore works in the Overworld only. `LF_ACTIVE` requires `DIMENSION == 0`.

## Light table

`LF_EMIT_COLOR` and `LF_EMIT_LEVEL` in `lightfield.glsl` hold the color and the vanilla light level of each id. `block.properties` maps the blocks to the ids. `emitter.glsl` decides which emitter blocks glow themselves.

The table is approximate in these points:

> **Needs maintenance.** Check this list when you change the table.

- Candles use one fixed level, whatever their count.
- Some weak vanilla lights are not in the table, for example sculk blocks, glow lichen and sea pickles.
- The table does not tell the charge states of the respawn anchor apart.
- Redstone blocks and wire give no light in vanilla. Their glow is a pack effect.

## Options

The options of this feature are the colored light group in [tools/options.mjs](../tools/options.mjs), with their values and preset values. `LIGHT_SHADOWS` is described in [LIGHT_SHADOW_VOLUME.md](LIGHT_SHADOW_VOLUME.md).

## Iris interfaces used

- `iris.features.required = CUSTOM_IMAGES COMPUTE_SHADERS`. The line is unconditional, so the pack needs these features even with colored light off.
- The image line syntax is `image.NAME = sampler format internalFormat type clear relative w h d`. The compute files are `#version 430` `.csh` files with `const ivec3 workGroups`.
- Shadow files exist only in `world0`.
- Voxy programs cannot declare the samplers.

## Cost

- The voxelization stores run inside the shadow pass. Every emitter vertex stores one byte. Many powered redstone wires add many stores.
- The flood fill runs at half rate or at full rate (`COLORED_LIGHT_QUALITY`).
- The lighting pass pays the hue fetches on lit pixels.
- When you turn colored light off, the fetches, the stores and the compute work stop.

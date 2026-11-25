# KESTREL block light shadow volume

This file describes the optional volume that gives block light a direction and a shadow factor. Interiors then show light pools at lamps and darker corners.

## Goal

Without this feature, interiors are dark between lamps. With it, light pools at lamps, walls show gradients and corners are darker. The cost is small and fixed, because the feature works on a voxel volume. It does not trace rays for each pixel.

## Files

| File | Role |
|---|---|
| `shaders/include/lighting/lightshadow.glsl` | The constants (`LS_*`), `LS_ACTIVE`, `LS_SAMPLE`, the sampler `lightvisTex` and `ls_shadow(rel, n)` for the fragment stage. |
| `shaders/program/shadowcomp_lightshadow.glsl` | The compute pass that fills `lightvis`. The thin file is `shaders/world0/shadowcomp2.csh`. It runs after the flood fill in `shadowcomp` and `shadowcomp1`. |
| `shaders/include/lighting/blocklight.glsl` | Two additions: the include, and `col *= ls_shadow(rel, n_world)` for non LOD pixels. The compiler sees them only under `LS_SAMPLE`. |
| `shaders/shaders.properties` | `image.lightvis` (always declared), profile flags and the screen entry. |

The option is `LIGHT_SHADOWS` (switch). It is off in Low, Lean, Balanced and Ultra. It is on in High. It needs `COLORED_LIGHT_ENABLE` and the Overworld (`LF_ACTIVE`).

When the option is off, the compiler sees no fragment code, no sampler and no compute body. The thin compute file still dispatches 8 x 8 x 16 groups of empty threads, because the `workGroups` constant is always present.

## Design

`lightvis` is an RGBA8 image with 128 x 64 x 128 cells. It uses the same torus addressing as `lightfield` (index = world cell and `LF_MASK`). The pack never clears it. The pack always declares it.

- rgb: the direction toward the strongest nearby light, times a confidence value. Stored as `dir * conf * 0.5 + 0.5`.
- a: the shadow factor (visibility times contact darkening). `a = 0` marks an opaque voxel. Air never stores a value below 0.04, so `a > 0.001` identifies air in the fragment stage.

### Compute (per voxel, half of the voxels each frame)

The pass uses red-black updates by world cell parity `(frameCounter & 1)`. This is the same indexing as the flood fill. Every voxel refreshes every second frame. The pass only reads its inputs (`lightvoxel`, `lightfield`), so there is no race.

1. Opaque voxel (code 255): store `(0.5, 0.5, 0.5, 0)`.
2. Field level `L = lightfield.a` is 0, so no light reaches the voxel: store `(0.5, 0.5, 0.5, 1)` and stop. This skips most of the window.
3. Gradient: `g = (L(x+1) - L(x-1), L(y+1) - L(y-1), L(z+1) - L(z-1))`.
   - The level falls with the path distance, so `g` points to the source.
   - A neighbor without light (opaque or dark) counts as the own level. Walls do not fake a gradient.
   - `dec = round(255 / COLORED_LIGHT_RANGE) / 255`, `conf = clamp(|g| / (1.5 dec), 0, 1)` and `dir = g / |g|`.
4. Visibility: march `LS_STEPS` (5) steps of one block from the voxel center along `dir`. Count the opaque `lightvoxel` cells (`hits`). `vis = 1 - LS_SHADOW_DEPTH * clamp((hits - 0.5) / 2, 0, 1) * conf`. The depth is 0.92. One grazing hit darkens a little (0.25 of the depth). Three or more hits darken fully.
5. Contact darkening: count the opaque cells `cnt` among the 26 neighbors. A flat wall behind the air voxel gives 9. An inside edge gives about 15. A corner gives about 19. `occ = clamp((cnt - 9) / 10, 0, 1)` and `contact = 1 - LS_CONTACT * occ`. `LS_CONTACT` is 0.75.
6. Store `(dir * conf * 0.5 + 0.5, max(vis * contact, 0.04))`.

### Consumption (`ls_shadow`, called from `block_light`)

`ls_shadow` uses the same sample position as the hue field: `rel + n * 0.55`, the air voxel in front of the surface. It uses 8 manual trilinear fetches with torus wrap. Opaque and empty cells have zero weight.

- `d` is the weighted mean of the decoded direction: `(rgb - 0.5) * 2`.
- `vis` is the weighted mean factor.
- `conf = |d|`.

The shader then computes:

- `facing = dot(n, d / conf)`
- `lit = mix(0.15, 1, clamp(0.7 facing + 0.3, 0, 1))`
- `shadow = vis * mix(1, lit, conf)`
- The result is `mix(1, shadow, edge_fade)`. The edge fade is the same as for the hue field. It is gone at the window border.

The result multiplies only the placed block light (`base * curve`). It does not multiply the handheld term. LOD pixels (including all Voxy pixels) and areas without data return 1.

The facing term has a reason. The vanilla light level is a flood fill value with no direction. A wall that faces away from the lamp is as bright as a wall that faces it. The facing term gives the pool and wall gradient look. The visibility march adds darkening where the gradient direction runs into geometry, for example behind pillars and around corners. The march does not trace a true line to the lamp. The flood fill already routes light around walls. The gradient is a path direction, not a line of sight.

### Design notes

- Direction and shadow factor share one RGBA8 image, so no separate direction volume exists.
- The volume reuses the 128 x 64 x 128 window of the hue field.
- The compute pass stores visibility and occupancy as one factor. Both are plain multipliers on the block light.

## Constants

All constants are in `lightshadow.glsl`:

- `LS_STEPS` 5
- `LS_SHADOW_DEPTH` 0.92
- `LS_CONTACT` 0.75
- `LS_FACING_FLOOR` 0.15

## Limits

- The flood fill uses an L1 (Manhattan) distance, so gradients lean toward the axes and diagonals. The trilinear fetch is the only smoothing.
- The march needs at least two hits to darken strongly. Walls that are one block thick darken only lightly. The flood fill already handles them.
- A voxel that enters the window shows the stale value of the wrapped cell for up to two frames. It is in the edge fade zone, where the factor mixes to 1.

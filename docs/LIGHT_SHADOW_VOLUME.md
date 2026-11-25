# KESTREL block light shadow volume

This file covers the optional volume that gives block light a direction and a shadow factor, so interiors show light pools at lamps and darker corners.

## Goal

Interiors are dark between lamps. Light pools at lamps. Walls show gradients and corners are darker. The feature has a small fixed cost, because it works on a voxel volume instead of tracing rays per pixel.

## Files

| File | Role |
|---|---|
| `shaders/include/lighting/lightshadow.glsl` | Constants (`LS_*`), `LS_ACTIVE`, `LS_SAMPLE`, the sampler `lightvisTex` and `ls_shadow(rel, n)` for the fragment stage. |
| `shaders/program/shadowcomp_lightshadow.glsl` | Compute pass that fills `lightvis`. Thin file `shaders/world0/shadowcomp2.csh` (runs after the flood fill in `shadowcomp` and `shadowcomp1`). |
| `shaders/include/lighting/blocklight.glsl` | Two additive edits: the include and `col *= ls_shadow(rel, n_world)` for non LOD pixels, compiled only under `LS_SAMPLE`. |
| `shaders/shaders.properties` | `image.lightvis` (unconditional), profile flags, screen entry. |

Option: `LIGHT_SHADOWS` (switch). Off in Low, Lean, Balanced and Ultra; on in High. Requires `COLORED_LIGHT_ENABLE` and the Overworld (`LF_ACTIVE`). When off, no fragment code, no sampler and no compute body are compiled. The thin compute file still dispatches 8 x 8 x 16 groups of empty threads (the `workGroups` constant is unconditional).

## Design

`lightvis` is RGBA8, 128 x 64 x 128, same torus addressing as `lightfield` (index = world cell and `LF_MASK`), not cleared, declared unconditionally.

- rgb: direction toward the strongest nearby light times a confidence, `dir * conf * 0.5 + 0.5`.
- a: shadow factor (visibility times contact darkening). `a = 0` marks an opaque voxel; air never stores below 0.04, so `a > 0.001` identifies air in the fragment stage.

### Compute (per voxel, half of the voxels per frame)

Red-black by world cell parity `(frameCounter & 1)`, the same indexing as the flood fill, so every voxel refreshes every second frame. Inputs are only read (`lightvoxel`, `lightfield`), so there is no race.

1. Opaque voxel (code 255): store `(0.5, 0.5, 0.5, 0)`.
2. Field level `L = lightfield.a` is 0 (no light reaches the voxel): store `(0.5, 0.5, 0.5, 1)` and stop. This skips most of the window.
3. Gradient: `g = (L(x+1) - L(x-1), L(y+1) - L(y-1), L(z+1) - L(z-1))`. The level falls with path distance, so `g` points to the source. A neighbor without light (opaque or dark) counts as the own level, so walls do not fake a gradient. `dec = round(255 / COLORED_LIGHT_RANGE) / 255`, `conf = clamp(|g| / (1.5 dec), 0, 1)`, `dir = g / |g|`.
4. Visibility: march `LS_STEPS` (5) steps of one block from the voxel center along `dir` and count opaque `lightvoxel` cells (`hits`). `vis = 1 - LS_SHADOW_DEPTH * clamp((hits - 0.5) / 2, 0, 1) * conf` with depth 0.92, so one grazing hit darkens a little (0.25 of the depth), three or more fully.
5. Contact darkening: count opaque cells `cnt` among the 26 neighbors. A flat wall behind the air voxel gives 9, an inside edge about 15, a corner about 19. `occ = clamp((cnt - 9) / 10, 0, 1)`, `contact = 1 - LS_CONTACT * occ` with 0.75.
6. Store `(dir * conf * 0.5 + 0.5, max(vis * contact, 0.04))`.

### Consumption (`ls_shadow`, called from `block_light`)

Same sample position as the hue field (`rel + n * 0.55`, the air voxel in front of the surface) with 8 manual trilinear fetches and torus wrap. Opaque and empty cells have zero weight. With `d` the weighted mean of the decoded direction (`(rgb - 0.5) * 2`), `vis` the weighted mean factor, `conf = |d|`:

`facing = dot(n, d / conf)`, `lit = mix(0.15, 1, clamp(0.7 facing + 0.3, 0, 1))`, `shadow = vis * mix(1, lit, conf)`, result `mix(1, shadow, edge_fade)` with the same edge fade as the hue field (gone at the window border).

The result multiplies only the placed block light (`base * curve`), not the handheld term. LOD pixels (including all Voxy) and areas without data return 1.

Why a facing term: the vanilla light level is a flood fill value without any direction, so a wall facing away from the lamp is as bright as one facing it. The facing term gives the pool and wall gradient look. The visibility march adds darkening where the gradient direction runs into geometry (behind pillars, around corners). It does not trace a true line to the lamp; the flood fill already routes light around walls, the gradient is a path direction, not a line of sight.

### Design notes

Direction is in the same RGBA8 image as the shadow factor, so no separate direction volume exists. The volume reuses the 128 x 64 x 128 window of the hue field. Visibility and occupancy are folded into one stored factor, because both are plain multipliers on the block light.

## Constants

`LS_STEPS` 5, `LS_SHADOW_DEPTH` 0.92, `LS_CONTACT` 0.75, `LS_FACING_FLOOR` 0.15, all in `lightshadow.glsl`.

## Limits

- The flood fill is an L1 (Manhattan) distance, so gradients lean toward axes and diagonals. The trilinear fetch is the only smoothing.
- The march needs at least two hits to darken strongly, so one block thick walls only darken lightly. The flood fill already handles them.
- A voxel that enters the window shows the stale value of the wrapped cell for up to two frames. It sits in the edge fade zone, where the factor is mixed to 1.

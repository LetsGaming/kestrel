# KESTREL block light shadow volume

This file describes the optional volume that gives block light a direction and a shadow factor. Interiors then show light pools at lamps and darker corners. The in-game tooltip calls it an unfinished test feature.

## Goal

Without this feature, a wall that faces away from a lamp is as bright as a wall that faces it. With it, walls show gradients and corners are darker. The cost is bounded, because the feature works on a voxel volume. It does not trace rays for each pixel.

## Files

| File | Role |
|---|---|
| `shaders/include/lighting/lightshadow.glsl` | The constants (`LS_*`), `LS_ACTIVE`, `LS_SAMPLE`, the sampler `lightvisTex` and `ls_shadow(rel, n)`. |
| `shaders/program/shadowcomp_lightshadow.glsl` | The compute pass that fills `lightvis`. The thin file is `shaders/world0/shadowcomp2.csh`. It runs after the flood fill. |
| `shaders/include/lighting/blocklight.glsl` | Calls `ls_shadow` for non LOD pixels with vanilla block light. |
| `shaders/shaders.properties` | `image.lightvis` and the program switch of `shadowcomp2`. |

The option is `LIGHT_SHADOWS`. It needs `COLORED_LIGHT_ENABLE` and the Overworld (`LF_ACTIVE`). [tools/options.mjs](../tools/options.mjs) shows which presets turn it on. When the option is off, `shaders.properties` disables `shadowcomp2`, and the compiler sees no fragment code and no sampler.

## Design

`lightvis` is an RGBA8 image with the same size and torus addressing as `lightfield` (see [ARCHITECTURE.md](ARCHITECTURE.md#lightfield-window-size)). The pack never clears it.

- rgb: the direction toward the strongest nearby light, times a confidence value. Stored as `dir * conf * 0.5 + 0.5`.
- a: the shadow factor (visibility times contact darkening). `a = 0` marks an opaque voxel. An air voxel never stores a value near 0, so `a > 0.001` identifies air.

### Compute

The pass uses the same red-black update as the flood fill. Every voxel refreshes every second frame. The pass only reads its inputs (`lightvoxel`, `lightfield`), so there is no race.

1. An opaque voxel stores `a = 0`.
2. A voxel that no light reaches stores factor 1 and stops. This skips most of the window.
3. Direction: the gradient of the field level over the six neighbors. The level falls with the path distance, so the gradient points to the source. A neighbor without light counts as the own level, so walls do not fake a gradient. The gradient length gives the confidence.
4. Visibility: march `LS_STEPS` blocks along the direction and count opaque cells. One grazing hit darkens a little. Several hits darken up to `LS_SHADOW_DEPTH`.
5. Contact darkening: count the opaque cells among the 26 neighbors. More cells than a flat wall gives (an edge or a corner) darken up to `LS_CONTACT`.
6. Store the direction and the product of both factors.

### Consumption (`ls_shadow`)

`ls_shadow` samples the air voxel in front of the surface with 8 manual trilinear fetches. Opaque and empty cells have no weight. It combines the stored factor with a facing term between the surface normal and the stored direction (floor `LS_FACING_FLOOR`). The effect fades out at the window border.

The result multiplies only the placed block light. It does not multiply the handheld light. LOD pixels (all Voxy pixels) and areas without data are not changed.

The march does not trace a true line to the lamp. The flood fill already routes light around walls, so the gradient is a path direction, not a line of sight.

## Limits

- The flood fill uses a Manhattan distance, so gradients lean toward the axes. The trilinear fetch is the only smoothing.
- The march needs more than one hit to darken strongly. Walls that are one block thick darken only lightly.
- A voxel that enters the window can show the old value of the wrapped cell for a short time. It is in the fade zone.

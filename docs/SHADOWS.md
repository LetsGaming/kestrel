# Solane shadows

This file describes the shadow map passes, the receiver function, the distance fade and the far terrain shading.

## Files

- `shaders/program/shadow.glsl`: the shared shadow vertex and fragment source. The thin files are `world0/shadow.vsh|fsh`, `shadow_cutout.vsh|fsh` (alpha tested) and `shadow_solid.vsh|fsh` (empty fragment). `shadow` is the fallback if Iris has no solid and cutout split. Only `world0` has these files, so the Nether and the End have no shadow pass. In our measurement an empty shadow pass still cost about 0.85 ms.
- `shaders/include/lighting/shadow.glsl`: the Iris constants, the distortion, `shadow_visibility`, the fade, the fallback and the LOD term.
- `shaders/include/lighting/surface.glsl`: `light_surface` calls `shadow_visibility`, cloud shadows and the screen space terms. The overload without a position marks the pixel as LOD.
- `shaders/include/lighting/screen_sun.glsl`: `contact_shadow` near the camera and `far_sun_occlusion` for far terrain. Only the deferred lighting pass uses them.

Callers with a position are the deferred lighting pass, the translucent gbuffers and the water surface. `voxy_translucent.glsl` has no position for shadows, and `program/voxy.json` declares no shadow uniform.

## Options

The shadow options are the shadow group in [tools/options.mjs](../tools/options.mjs), with their values and preset values. The player always casts a shadow (`shadowPlayer = true`). `COMPAT_SHADOW_MANUAL_COMPARE` defines `SHADOW_MANUAL_COMPARE`: the shader then reads `shadowtex1` as a plain depth texture and compares by hand. Use it if hardware compare fails on a GPU.

## Formulas

Let `D` = `SHADOW_DISTANCE`, `N` = `SHADOW_QUALITY` and `k` = `SHADOW_DISTORT`. The Iris shadow projection is orthographic with half extent `D`.

- **Position to map.** `sc = shadowProjection * (shadowModelView * vec4(rel, 1))`. `rel` is the camera relative world position.
- **Distortion** (the same in the shadow vertex stage and in the receiver): `xy' = xy / (|xy| * (1 - k) + k)`. The texel density, compared with the undistorted map, is `1/k` at the center and `k` at the rim.
- **Texel size in blocks at radius `r`.** `T(r) = (2D/N) * d^2 / k` with `d = r (1 - k) + k`. It sets the bias.
- **Normal offset.** `rel' = rel + n * T * (0.5 + 1.5 * sin_theta)`.
- **Slope scaled depth bias in blocks.** `T * (0.5 + kernel * min(tan_theta, 4))`. The shader converts it to map depth with `shadowProjection[2][2]`, so the unknown near and far planes do not matter.
- **Filter.** A rotated Vogel disk of hardware compare taps on `shadowtex1`. This texture holds opaque casters only, so water and glass cast no shadow. The program of the translucent terrain (`shadow`) clips water, which no reader would see. The rotation comes from the blue noise.
- **Output.** `mix(vis * gate, fallback, fade)`. The gate uses the sky light and stops leaks in caves. The fallback is a function of the sky light, shaded by the far terrain term.

## Fade

The fade removes the visible shadow edge and the pop-in of distant shadows. It works on the position inside the map volume, from `SHADOW_FADE_START` percent of the distance to `SHADOW_FADE_B`, which ends about one chunk inside the map. The shader therefore never needs casters that Iris culls by chunk. Beyond the end, the shader skips the taps. LOD pixels use the same fallback, so near terrain and LOD terrain meet without a seam.

## Stability under camera motion

Iris snaps the shadow camera in light space to `shadowIntervalSize`. The pack sets it to a whole number of shadow texels (the ladder in `shadow.glsl`), so the texel grid is fixed in the world between snaps. The distortion center is the snapped camera, so the distorted texels are fixed too. The cost is a small shift at each snap. TAA hides it.

## Far terrain

`lod_sun_visibility(sky_lm, n, l)` is the sun share for LOD pixels: the fallback, the slope term and `SUN_FAR_PRIOR` (an estimate of terrain self shadowing).

- `far_shade_term(n, l)` (`FAR_SHADE` 1 and above) darkens slopes that face away from the light.
- `FAR_SHADE` 2 adds valley darkening in the AO pass and in `surface.glsl`, and `far_sun_occlusion`: a few screen space depth taps toward the light, for LOD pixels and for terrain beyond the shadow map.
- Near shadows do not change with these terms.

`far_fade(d, a, b)` in `include/math.glsl` is the shared ramp from 1 to 0.

## Filter size

The number of taps follows `SHADOW_QUALITY` (`SHADOW_FILTER_TAPS`). `SHADOW_SOFTNESS` sets the kernel radius near the player (`SHADOW_KERNEL_TEXELS`) and its growth toward the rim (`SHADOW_KERNEL_GROWTH`). The radius at the rim is the same for every softness, so the shadow never visibly stops. Fewer taps cannot cover a wide kernel without grain.

## Iris interfaces used

- The shadow vertex shader uses `vaPosition`, `modelViewMatrix`, `projectionMatrix` and `chunkOffset`. The alpha test uses `gtexture` and `vaUV0`. It also applies the plant sway, so shadows move with the plants.
- Constants: `shadowMapResolution`, `shadowDistance`, `shadowHardwareFiltering` and `shadowIntervalSize`.
- Uniforms: `shadowModelView`, `shadowModelViewInverse`, `shadowProjection` and `blockEntityId`. Sampler: `shadowtex1`.
- Properties: `shadowPlayer`, `shadowEntities`, `shadowBlockEntities` and, with colored light on, `shadowLightBlockEntities` (see [COLORED_LIGHT.md](COLORED_LIGHT.md)).
- The map follows the light that Iris chooses. The receiver uses `light_direction()`. The two can differ a little at the horizon, where the light is near zero.
- The pack does not set `shadowDistanceRenderMul`: any value of 0 or more locks the Iris Max Shadow Render Distance slider. Without it, that slider sets how far Iris looks for shadow casters.

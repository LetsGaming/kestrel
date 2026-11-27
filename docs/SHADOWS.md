# KESTREL shadows

This file describes the shadow map passes, the receiver function, the distance fade and the shadow options.

## Files

- `shaders/program/shadow.glsl`: the shared shadow vertex and fragment source. The thin files are `world0/shadow.vsh|fsh`, `shadow_cutout.vsh|fsh` (alpha tested) and `shadow_solid.vsh|fsh` (empty fragment, no texture, no discard). `shadow` is the fallback if Iris has no `shadow_solid` and `shadow_cutout` split. Only `world0` has these files. When `world-1` and `world1` have no shadow program, they have no shadow pass at all. An empty pass costs about 0.85 ms.
- `shaders/include/lighting/shadow.glsl`: the Iris constants, the distortion, the receiver function `shadow_visibility`, the fade and the LOD hook `lod_sun_visibility`.
- `shaders/include/lighting/surface.glsl`: `light_surface(..., flags, rel)` calls `shadow_visibility`. The overload with 5 arguments serves callers that have no position. It marks them as LOD (sky light fallback).
- Callers with a position: `deferred_lighting.glsl` (`rel`) and `gbuffers_translucent.glsl` (`v_rel`). `voxy_translucent.glsl` uses the overload with 5 arguments. `voxy.json` declares no shadow uniform, because LOD pixels never sample the map.

## Options

| Define | Default | Values | Notes |
|---|---|---|---|
| SHADOW_QUALITY | 1536 | 1024 1536 2048 | map resolution |
| SHADOW_DISTANCE | 128 | 64 96 128 160 192 | blocks; ortho half extent |
| SHADOW_FADE_START | 80 (Low, Lean 65) | 50 to 80 | percent of the distance where the fade starts |
| SHADOW_SOFTNESS | 0 | 0 Sharp, 1 Normal, 2 Soft | near field kernel (see "Filter") |
| SHADOW_DISTORT_K | 30 | 30 40 50 | distortion strength (see "Filter") |
| CONTACT_SHADOWS | 1 | 0 1 | small shadows near the player |
| FAR_SHADE | 2 | 0 1 2 | shading of land beyond the shadow map |
| SHADOW_ENTITIES | 0 | 0 1 | `shadowEntities` in shaders.properties |
| SHADOW_BLOCK_ENTITIES | 0 | 0 1 | `shadowBlockEntities` |

The number of compare taps follows SHADOW_QUALITY. The 1024 map uses 4 taps. The larger maps use 6 taps.

The presets set the map size and the distance: Low 1024/64, Lean 1024/96, Balanced 1536/128, High 2048/192, Ultra 1536/192. The player shadow is always on (`shadowPlayer = true`).

`SHADOW_MANUAL_COMPARE` is a compile-only switch. Define it before you include `shadow.glsl`. It samples `shadowtex1` as a plain depth texture and compares by hand. Use it if hardware compare does not work on a GPU. The option `COMPAT_SHADOW_MANUAL_COMPARE` exposes it.

## Formulas

Let `D` = SHADOW_DISTANCE, `N` = SHADOW_QUALITY and `k` = 0.30 (SHADOW_DISTORT). The Iris shadow projection is orthographic with half extent `D`. A clip xy radius `r = 1` is exactly `D` blocks in the light plane.

- **Position to map.** `sc = shadowProjection * (shadowModelView * vec4(rel, 1))`. `rel` is the camera relative world position (feet player space).
- **Distortion** (the same in the shadow vertex stage and in the receiver): `xy' = xy / (|xy| * (1 - k) + k)`. The texel density, compared with the undistorted map, is `1/k` at the center and `k` at the rim. For `D = 128` and `N = 1536`, the undistorted texel is 0.167 blocks. The distorted texel is 0.050 at the center, about 0.32 at r = 0.65 and 0.55 at the rim.
- **Texel size in blocks at radius `r`.** `T(r) = (2D/N) * d^2 / k` with `d = r (1 - k) + k`. This is the inverse of the distortion derivative `k / d^2`. It sets the bias.
- **Normal offset.** `rel' = rel + n * T * (0.5 + 1.5 * sin_theta)`, with `sin_theta = sqrt(1 - ndl^2)`.
- **Slope scaled depth bias in blocks.** `T * (0.5 + 1.5 * min(tan_theta, 4))`, with `tan_theta = sin_theta / max(ndl, 0.08)`. The shader converts it to the 0..1 depth with `0.5 * |shadowProjection[2][2]|`, so the unknown ortho near and far planes do not matter. 1.5 is the kernel radius in texels.
- **Filter.** 4 or 6 taps on a Vogel disk. `angle = i * 2.39996 + rot` and `radius = sqrt((i + 0.5) / taps) * kernel` in map uv. `rot = blue(px, frameCounter) * 2 pi` (the shared blue noise). Each tap is one hardware compare (2x2 bilinear) on `shadowtex1`. This texture holds opaque casters only, so there are no water or glass shadows. The section "Filter" below describes the kernel.
- **Output.** `mix(vis * gate, fallback, fade)`. `gate = smoothstep(0.05, 0.25, sky_light)` stops leaks in caves. `fallback = smoothstep(0.55, 0.95, sky_light)`.

## How the fade works

The fade removes the visible shadow edge and the pop-in of distant shadows.

`extent = max(|sc.xy|, |sc.z|)` is the true position inside the map volume. The value 1 means the map border or the end of the depth slab. `fade = smoothstep(A, B, extent)`. `A = SHADOW_FADE_START / 100` and `B = min(0.98, max(1 - 16 / D, A + 0.15))`.

- Default SHADOW_FADE_START 80: A = 0.80 and B = 0.95. The band is 19 blocks wide at 128. The fade ends at 121.6 blocks.
- Low and Lean start at 65: A = 0.65 and B = 0.875. The band is 29 blocks wide at 128.

The end of the fade is one chunk inside the map. For this reason, the fade never needs casters that Iris culls by chunk. Beyond B, the shader skips the taps and uses the sky light term. LOD pixels use the same term. Near terrain, the fade zone and LOD terrain meet without a seam. Distant cast shadows disappear gradually. They do not cut off.

## Stability under camera motion

Iris snaps the shadow camera in light space to `shadowIntervalSize`. The pack sets it to 12 shadow texels (`24 D / N` blocks, which is 2.0 at 128 and 1536). The texel grid is then fixed in the world between snaps. The distortion center is the snapped camera, so the distorted texels are fixed in the world too. The cost is a small shift every interval (about 2 blocks of travel). TAA hides this shift.

If shimmering shows, `shadow.vsh` can offset `p.xy` by `T0 * round(L / T0) - L`, with `L = (mat3(shadowModelView) * cameraPosition).xy` and `T0 = 2D/N`. This needs `cameraPosition` and `shadowModelView` in the shadow vertex stage. The pack does not enable it.

## LOD hook

`lod_sun_visibility(sky_lm)` returns the sky light fallback. A LOD screen space sun march would replace its body. The march has 16 steps and uses dither. It would run only on `GB_FLAG_LOD` pixels, in `deferred2` after the depth merge. The signature would then need `rel` and the light direction. `light_surface` already forwards the LOD flag.

## Iris interfaces used

- The core style shadow vertex shader uses `vaPosition`, `modelViewMatrix`, `projectionMatrix` and `chunkOffset`. The alpha test uses `gtexture` and `vaUV0`.
- Constants: `shadowMapResolution`, `shadowDistance`, `shadowHardwareFiltering` and `shadowIntervalSize`.
- Uniforms: `shadowModelView` and `shadowProjection`. Sampler: `shadowtex1`.
- Properties: `shadowPlayer`, `shadowEntities` and `shadowBlockEntities`.
- The map follows the light that Iris chooses. The receiver uses `light_direction()`: the sun when it is above the horizon, else the moon opposite. The two can differ by a few degrees at the horizon. There the light intensity is near zero.
- The pack does not set `shadowDistanceRenderMul`: any value of 0 or more locks the Iris Max Shadow Render Distance slider. Without it, that slider sets how far Iris looks for shadow casters.

## Far terrain shade and fade helper

`far_fade(d, a, b)` in `include/math.glsl` is the shared smooth ramp from 1 to 0. The shadow fade calls it.

`far_shade_term(n, l)` (FAR_SHADE 1 and above) multiplies the sky light fallback by `(0.6 + 0.4 n.y) * mix(1, wrap, 0.5)`. Here `wrap = pow(saturate(n.l * 0.5 + 0.5), 1.5)`. It applies to LOD pixels at full weight. It applies to vanilla pixels through the existing fade weight. Near shadows do not change, and the LOD border has no step.

FAR_SHADE 2 adds the valley term in the AO pass and in `surface.glsl`. `SUN_FAR_PRIOR` (0.82) is the share of the sun that reaches terrain beyond the map. It is an estimate of terrain self shadowing.

## Filter

- `SHADOW_SOFTNESS` sets the kernel radius in shadow texels near the player (0.9, 1.2 or 1.5). It also sets how the radius grows toward the rim of the map. The radius at the rim is the same for every softness, so the shadow never visibly stops. With 6 taps, the growth is 3.33, 2.25 or 1.6. With 4 taps, the growth is 2.0, 1.25 or 0.8. Four taps cannot cover a wide kernel without grain.
- `SHADOW_DISTORT_K` 30, 40 or 50 sets `SHADOW_DISTORT` to 0.30, 0.40 or 0.50 for the shadow vertex stage and the receiver.

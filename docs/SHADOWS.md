# KESTREL shadows

This file covers the shadow map passes, the receiver function, the distance fade and the shadow options.

## Files

- `shaders/program/shadow.glsl`: shared shadow vertex and fragment source. Thin files `world0/shadow.vsh|fsh`, `shadow_cutout.vsh|fsh` (alpha tested) and `shadow_solid.vsh|fsh` (empty fragment, no texture, no discard). `shadow` is the fallback if Iris has no `shadow_solid` and `shadow_cutout` split. Only `world0` has them. No shadow program in `world-1` and `world1` means no shadow pass at all there (an empty pass costs about 0.85 ms).
- `shaders/include/lighting/shadow.glsl`: Iris constants, distortion, receiver function `shadow_visibility`, fade, LOD hook `lod_sun_visibility`.
- `shaders/include/lighting/surface.glsl`: `light_surface(..., flags, rel)` calls `shadow_visibility`. The 5 argument overload serves callers without a position and marks them LOD (sky light fallback).
- Callers with position: `deferred_lighting.glsl` (`rel`), `gbuffers_translucent.glsl` (`v_rel`). `voxy_translucent.glsl` uses the 5 argument overload. `voxy.json` declares no shadow uniform because LOD pixels never sample the map.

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

The compare tap count follows SHADOW_QUALITY: the 1024 map takes 4 taps, the larger maps take 6.

Presets set map and distance: Low 1024/64, Lean 1024/96, Balanced 1536/128, High 2048/192, Ultra 1536/192. Player shadow is always on (`shadowPlayer = true`). The compile-only switch `SHADOW_MANUAL_COMPARE` (defined before `shadow.glsl` is included) samples `shadowtex1` as a plain depth texture and compares by hand. Use it if hardware compare does not work on a GPU. It is exposed as the option `COMPAT_SHADOW_MANUAL_COMPARE`.

## Formulas

Let `D` = SHADOW_DISTANCE, `N` = SHADOW_QUALITY, `k` = 0.30 (SHADOW_DISTORT). The Iris shadow projection is orthographic with half extent `D`, so clip xy radius `r = 1` is exactly `D` blocks in the light plane.

- Position to map: `sc = shadowProjection * (shadowModelView * vec4(rel, 1))` with `rel` the camera relative world position (feet player space).
- Distortion (shadow vertex and receiver, identical): `xy' = xy / (|xy| * (1 - k) + k)`. Texel density versus the undistorted map is `1/k` at the center and `k` at the rim. For `D = 128`, `N = 1536`: undistorted texel 0.167 blocks, center 0.050, r = 0.65 about 0.32, rim 0.55.
- Texel size in blocks at radius `r`: `T(r) = (2D/N) * d^2 / k` with `d = r (1 - k) + k` (inverse of the distortion derivative `k / d^2`). This is the inverse bias.
- Normal offset: `rel' = rel + n * T * (0.5 + 1.5 * sin_theta)`, `sin_theta = sqrt(1 - ndl^2)`.
- Slope scaled depth bias in blocks: `T * (0.5 + 1.5 * min(tan_theta, 4))`, `tan_theta = sin_theta / max(ndl, 0.08)`. It is converted to the 0..1 depth by `0.5 * |shadowProjection[2][2]|`, so the unknown ortho near and far planes do not matter. 1.5 is the kernel radius in texels.
- Filter: 4 or 6 taps on a Vogel disk, `angle = i * 2.39996 + rot`, `radius = sqrt((i + 0.5) / taps) * kernel` in map uv, `rot = blue(px, frameCounter) * 2 pi` (shared blue noise). Each tap is one hardware compare (2x2 bilinear) on `shadowtex1` (opaque casters only, no water or glass shadows). The kernel is described in "Filter" below.
- Output: `mix(vis * gate, fallback, fade)` with `gate = smoothstep(0.05, 0.25, sky_light)` (stops leaks in caves) and `fallback = smoothstep(0.55, 0.95, sky_light)`.

## How the fade works

The fade removes the visible shadow edge and the pop-in of distant shadows.

`extent = max(|sc.xy|, |sc.z|)` is the true position inside the map volume (1 means the map border or its depth slab ends). `fade = smoothstep(A, B, extent)` with `A = SHADOW_FADE_START / 100` and `B = min(0.98, max(1 - 16 / D, A + 0.15))`. With the default SHADOW_FADE_START 80: A = 0.80, B = 0.95, a band of 19 blocks at 128 (the fade ends at 121.6 blocks). With the Low and Lean start of 65: A = 0.65, B = 0.875, a band of 29 blocks at 128. The end is one chunk inside the map, so casters that Iris culls by chunk are never needed in the fade. Beyond B the taps are skipped and the sky light term is used. LOD pixels use the same term, so near terrain, fade zone and LOD terrain meet without a seam. Distant cast shadows disappear gradually instead of cutting off.

## Stability under camera motion

Iris snaps the shadow camera in light space to `shadowIntervalSize`. The pack sets it to 12 shadow texels (`24 D / N` blocks: 2.0 at 128 and 1536), so the texel grid is world-fixed between snaps. The distortion center is the snapped camera, so distorted texels are world-fixed too. The cost is a small shift every interval (about 2 blocks of travel), which TAA hides. If shimmering shows, `shadow.vsh` can offset `p.xy` by `T0 * round(L / T0) - L` with `L = (mat3(shadowModelView) * cameraPosition).xy` and `T0 = 2D/N`. This needs `cameraPosition` and `shadowModelView` in the shadow vertex stage and is not enabled.

## LOD hook

`lod_sun_visibility(sky_lm)` returns the sky light fallback. A LOD screen space sun march (16 steps, dithered, only on `GB_FLAG_LOD` pixels, in `deferred2` after the depth merge) would replace its body. The signature then needs `rel` and the light direction. `light_surface` already forwards the LOD flag.

## Iris interfaces used

- Core style shadow vertex shader: `vaPosition`, `modelViewMatrix`, `projectionMatrix`, `chunkOffset`; `gtexture` and `vaUV0` for the alpha test.
- Constants `shadowMapResolution`, `shadowDistance`, `shadowHardwareFiltering`, `shadowIntervalSize`.
- Uniforms `shadowModelView`, `shadowProjection`, sampler `shadowtex1`.
- Properties `shadowPlayer`, `shadowEntities`, `shadowBlockEntities`.
- The map follows the light Iris chooses. The receiver uses `light_direction()` (sun above the horizon, moon opposite). They can differ by a few degrees at the horizon, where light intensity is near zero.
- The pack never sets `shadowDistanceRenderMul`, because it locks the Iris Max Shadow Render Distance slider.

## Far terrain shade and fade helper

`far_fade(d, a, b)` in `include/math.glsl` is the shared smooth 1 to 0 ramp. The shadow fade calls it. `far_shade_term(n, l)` (FAR_SHADE 1 and above) multiplies the sky light fallback by `(0.6 + 0.4 n.y) * mix(1, wrap, 0.5)`, where `wrap = pow(saturate(n.l * 0.5 + 0.5), 1.5)`. It applies to LOD pixels at full weight and to vanilla pixels through the existing fade weight, so near shadows are untouched and the LOD border has no step. FAR_SHADE 2 adds the valley term in the AO pass and in `surface.glsl`. `SUN_FAR_PRIOR` (0.82) is the share of the sun that reaches terrain beyond the map, an estimate of terrain self shadowing.

## Filter

- `SHADOW_SOFTNESS` sets the kernel radius in shadow texels near the player (0.9, 1.2 or 1.5) and its growth toward the rim of the map. The rim radius is the same at every softness, so the shadow never visibly stops. With 6 taps the growth is 3.33, 2.25 or 1.6. With 4 taps it is 2.0, 1.25 or 0.8, because 4 taps cannot cover a wide kernel without grain.
- `SHADOW_DISTORT_K` 30, 40 or 50 sets `SHADOW_DISTORT` to 0.30, 0.40 or 0.50 for the shadow vertex stage and the receiver.

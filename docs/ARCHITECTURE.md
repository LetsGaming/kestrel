# KESTREL architecture

This file describes the file layout, the pass list, the buffers and the shared interfaces of the deferred pipeline.

## Layout

- `shaders/shaders.properties`, `settings.glsl`, `lang/en_us.lang`: the pack configuration.
- `shaders/program/`: one shared source file for each logical pass. The vertex half (`STAGE_VERTEX`) and the fragment half (`STAGE_FRAGMENT`) are in the same file.
- `shaders/world0`, `world-1`, `world1`: thin stage files only. Each file defines `DIMENSION` (0, -1 or 1), the stage macro, the switches for its program and the `DRAWBUFFERS` comment. Then it includes `/program/<name>.glsl`. The three folders hold the same set of files.
- `shaders/include/`: `uniforms`, `gbuffer`, `noise`, `math`, `color`, `space`, `targets`, `lighting/{ambient,blocklight,shadow,surface}`, `sky/{sky,fog}` and `post/tonemap`.
- Each program includes `settings.glsl` once, as its first include. The file has no include guard.

## Pass list in Iris order

| # | Iris program | Shared source | Resolution | Reads | Writes |
|---|---|---|---|---|---|
| 1 | `gbuffers_terrain`, `entities`, `block`, `hand`, `basic`, `textured`, `textured_lit`, `spidereyes`, `beaconbeam` | `gbuffers_opaque.glsl` | full | `gtexture` | colortex1, colortex2 |
| 1b | Voxy opaque | `voxy_opaque.glsl` | full | Voxy sampled colour | colortex1, colortex2 (lod flag) |
| 1c | `gbuffers_skybasic`, `skytextured`, `clouds`, `armor_glint`, `damagedblock` | `gbuffers_sky.glsl` | full | none | none (discard) |
| 2a | `deferred` (AO, optional) | `deferred_ao.glsl` | half | depthtex0, colortex1, colortex2 | colortex4 |
| 2b | `deferred1` (clouds, world0 only, optional) | `deferred_clouds.glsl` | half | colortex9 (its own history; no depth read) | colortex9 |
| 2 | `deferred2` (lighting) | `deferred_lighting.glsl` | full | colortex1, colortex2, colortex4, colortex9, depthtex0 | colortex0 |
| 2c | `deferred3` (volumetric light march, world0 only, optional) | `deferred_vl.glsl` | 1/2 or 1/4 | depthtex0 | colortex10 |
| 2d | `deferred5` (underwater direction map, world0 only, only with UNDERWATER_MIRROR 3) | `deferred_uwmap.glsl` | fixed 256 by 64 | colortex0, depthtex0, colortex14, colortex15 | colortex14, colortex15 |
| 3 | `gbuffers_water`, `hand_water`, `weather`, `entities_translucent`, `particles_translucent` | `gbuffers_translucent.glsl` | full | `gtexture` | colortex3 (premultiplied) |
| 3b | Voxy translucent | `voxy_translucent.glsl` | full | Voxy sampled colour | colortex3 |
| 4 | `composite` | `composite_blend.glsl` | full | colortex0, colortex3, colortex10, colortex11 | colortex0 |
| 4b | `composite1` to `composite3` (bloom, optional) | `composite_bloom.glsl` | scaled | colortex0, colortex6 to colortex8 | colortex6 to colortex8 |
| 5 | `composite4` (`#version 430`) | `composite_grade.glsl` | full | colortex0, noisetex, image `exposurestate` | colortex2 (LDR, dithered) |
| 5b | `composite5` (TAA or FXAA resolve, exposure state write, `#version 430`) | `composite_taa.glsl` | full | colortex0, colortex2, colortex5, history, image `exposurestate` | colortex5 (and the display image when TAA or FXAA is on), image `exposurestate` (one fragment, EXPOSURE_MODE 1) |
| 6 | `final` | `final.glsl` | display | colortex2 | screen |

The passes before `composite` run in this order:

1. `prepare` writes the cloud shadow map (256 by 256) into colortex13. It runs only when CLOUD_SHADOW_MAP is above 0.
2. `deferred` (AO)
3. `deferred1` (clouds)
4. `deferred2` (lighting)
5. `deferred3` (volumetric light march)

Then `composite` to `composite5` run. The LDR output goes to colortex2, so the dither is stored in an 8 bit buffer.

## Buffer table

| Target | Format | Scale | Cleared | Written by | Read by |
|---|---|---|---|---|---|
| colortex0 | RGBA16F | 1 | yes (default) | deferred2, composite | composite, composite4 |
| colortex1 | RGBA8 | 1 | no | opaque gbuffers, Voxy opaque | deferred, deferred2 |
| colortex2 | RGBA8 | 1 | no | opaque gbuffers, Voxy opaque, composite4 | deferred2, final |
| colortex3 | RGBA16F | 1 | yes, to 0 | translucent gbuffers, Voxy translucent | composite |
| colortex4 | RG16F | 1/2 | | deferred (AO) | deferred2 |
| colortex5 | RGBA8 | 1 | no (`colortex5Clear = false`) | composite5 (TAA history) | composite5 |
| colortex6 to colortex8 | RGBA16F | 1/2 to 1/32 (bloom) | | composite1 to composite3 | composite1 to composite4 |
| colortex9 | RGBA16F | 1/2 | | deferred1 (clouds) | deferred2 |
| colortex10 | RGBA16F | 1/2 or 1/4 | | deferred3 (light shafts) | composite |
| colortex11 | RGBA8 | 1 | | gbuffers_water (water slope in rg, sky reflection weight in b) | composite |
| colortex14 | RGBA16F | fixed 256 by 64 | no (`colortex14Clear = false`) | deferred5 (underwater direction map: scene color, confidence in a) | deferred5, composite |
| colortex15 | R16F | fixed 256 by 64 | no | deferred5 (hit depth below the eye) | deferred5, composite |
| noisetex | `textures/blue_noise.png` 256x256 | fixed | | | composite4 |

The adaptive exposure state is in `exposurestate`. This is a persistent 1x1 image. It is declared as `image.exposurestate` in `shaders.properties` and as `layout(rgba8) uniform image2D` in GLSL. It is never cleared. `composite4` and `composite5` use `#version 430` in all three dimensions.

- Red and green hold the 16 bit log2 gain.
- Alpha 1 marks the state as valid. An image that was never written reads alpha 0.
- Blue is free. With DEBUG_VIEW 14, it holds the low byte of `frameCounter`.
- Only `composite5` writes the image. It writes the fragment at (0, 0) with `imageStore`.
- `composite4` reads the gain with `imageLoad`. It reads the value that `composite5` wrote one frame earlier.
- EXPOSURE_MODE is 0 by default.

The `/* const ... */` lines in `include/targets.glsl` set the formats and the clears. `deferred2`, `composite4` and `final` include this file. Iris reads these directives only in a multi-line comment block. It ignores the one-line form.

## Interfaces

### Gbuffer encoding
`include/gbuffer.glsl` holds two functions:

- `encode_gbuffer(n_world, lm, albedo, ao, material, flags, out c1, out c2)`
- `decode_gbuffer(c1, c2, out n_world, out lm, out albedo, out ao, out material, out flags)`

The targets hold this data:

- colortex1 (RGBA8): octahedral normal x and y, block light, sky light.
- colortex2 (RGBA8): albedo rgb in sRGB, flags in alpha.

Other facts:

- Normals are in world space. Voxy normals come from `lod_face_normal(face)`.
- Vanilla AO stays in the vertex color (`separateAo = false`).
- The material id is not stored.

### Uniforms

`include/uniforms.glsl` is the only file that declares Iris uniforms and samplers. It also declares the vertex matrices under `STAGE_VERTEX`. The gbuffer and translucent programs declare `gtexture` themselves, because it is different in each program.

### Noise

`include/noise.glsl` holds these functions:

- `ign(ivec2 px, int frame)`
- `blue(ivec2 px, int frame)`: fragment stage only. It reads the blue noise texture with a golden ratio offset for each frame. When `NOISE_BLUE_TEXTURE` is off, it uses a hash.
- `hash12`, `hash13` and `hash_u`

### Lighting

- `shadow_visibility` in `lighting/shadow.glsl`. See SHADOWS.md.
- `sky_ambient(n_world, sky_lm)` in `lighting/ambient.glsl`.
- `block_light(lm_block, n_world, rel, flags)` in `lighting/blocklight.glsl`.
- `fog_apply(color, pos, dir)` in `sky/fog.glsl`. `pos` is camera relative. `dir` is normalized. Both are in world space.
- `light_surface(albedo_lin, n_world, lm, ao, flags)` in `lighting/surface.glsl` combines them. `deferred2`, the translucent programs and Voxy translucent call it.

### Sky

- `include/sky/sky.glsl` holds `sky_radiance(dir)` and `sun_disk(dir)`. `sky_radiance` is an analytic model with no LUT. `sun_disk` draws the sun and moon discs and the stars.
- `include/sky/clouds.glsl` holds the cloud march and its history. Pass `deferred1` runs it. `cloud_shadow_at` is the cloud shadow lookup.

### Option naming

Option names use upper snake case. The prefix names the area: `LIGHT_`, `FOG_`, `CLOUDS_`, `WATER_`, `GRADE_`, `NOISE_` or `PROFILE_`. Options that apply to one dimension use `NETHER_` or `END_`. Each option is a plain `#define` with the Iris comment syntax in `settings.glsl`.

### Presets

`LICENSE` and `shaders/shaders.properties` are at the pack root. The profile names are `LOW`, `LEAN`, `BALANCED`, `HIGH` and `ULTRA`. They set `PROFILE_ID`. The options that change cost are plain defines, so a tool can override them. See `tools/gen_profiles.mjs`.

## Gbuffer flag bit budget

The flags are in the alpha byte of colortex2. The byte has 8 bits. `encode_gbuffer` in `include/gbuffer.glsl` stores it as `float(flags & 255) / 255.0`. TAA and the grade pass read the same byte. The defines are at the top of `include/gbuffer.glsl`.

| Bit | Value | Define | State | Stored |
|---|---|---|---|---|
| 0 | 1 | `GB_FLAG_ENTITY` | used (entities, TAA and AO masks) | yes |
| 1 | 2 | `GB_FLAG_HAND` | used (hand, TAA mask, held light) | yes |
| 2 | 4 | `GB_FLAG_EMISSIVE` | used (emissive blocks, entities, labPBR emission) | yes |
| 3 | 8 | `GB_FLAG_FOLIAGE` | used (block ids 101 to 113, set in `gbuffers_opaque.glsl`, read by AO, leaf light, shadow) | yes |
| 4 | 16 | `GB_FLAG_LOD` | used (Voxy and other LOD pixels) | yes |
| 5 | 32 | `GB_FLAG_TRANSLUCENT_BEHIND` | free: defined, never read and never written | no |
| 6 | 64 | `GB_FLAG_METAL` | used (labPBR metal, `COMPAT_LABPBR` only) | yes |
| 7 | 128 | `GB_FLAG_EMITTER` | used (strong emitter classes, HDR boost in `surface.glsl`) | yes |
| 8 | 256 | `GB_FLAG_NO_SHADOW` | shader local, ORed in before `light_surface`; the `& 255` drops it | no |

Seven of the eight stored bits are in use. Bit 5 is free. You can reuse its define.

With `COMPAT_LABPBR`, colortex1 stores the lightmap with 6 bits per channel. This makes room for 4 bits of material. Colortex1 has no free bits in that case.

A new flag has two possible homes:

- The unused low bits of colortex1. This works only when `COMPAT_LABPBR` is off.
- A second RGBA8 target. This uses a colortex slot. All 16 slots are in use. Iris 1.10.5 and later allow 32.

## Lightfield window size table

The colored light window has 128 x 64 x 128 cells. It is centered on `floor(cameraPosition)`. It is addressed as a torus: `index = cell & LF_MASK`. Several files hold the size as a literal. If you change one value and not the others, some cells are never visited or a write goes outside the image. The masks need powers of two.

| File | What it holds | Value |
|---|---|---|
| `shaders/shaders.properties` | image sizes of `lightfield`, `lightvoxel`, `lightvis` | `128 64 128` |
| `shaders/include/lighting/lightfield.glsl` | `LF_SIZE`, `LF_HALF`, `LF_MASK` | `ivec3(128, 64, 128)`, `ivec3(64, 32, 64)`, `ivec3(127, 63, 127)` |
| `shaders/world0/shadowcomp.csh`, `shadowcomp1.csh`, `shadowcomp2.csh` | compute dispatch `workGroups` | `ivec3(8, 8, 16)` |
| `shaders/program/shadowcomp_light.glsl` | `local_size` | 8 x 8 x 8 |
| `shaders/program/shadowcomp_lightshadow.glsl` | `local_size` | 8 x 8 x 8 |

The compute programs use a checkerboard: `w = (2 * g.x + sx, g.y, g.z)`. For this reason, x covers `2 * 8 * 8 = 128`, y covers `8 * 8 = 64` and z covers `16 * 8 = 128`.

`docs/COLORED_LIGHT.md` and `docs/LIGHT_SHADOW_VOLUME.md` repeat the size. `COLORED_LIGHT_DISTANCE` (32, 48 or 64) must not exceed `LF_HALF` (64 in x and z). The voxelizer keeps cells up to that distance plus 2 to 5. The window bounds test drops the other cells.

## Dimensions and LOD

- `DIMENSION` 0 takes the sun and moon from `sunPosition`.
- `DIMENSION` -1 uses a constant ambient light from `fogColor`. It has no direct light.
- `DIMENSION` 1 uses a fixed purple light and a constant sky gradient.
- Each world folder has a `voxy.json` that wraps `program/voxy.json`. The LOD gbuffers write the gbuffer targets with the LOD flag. See IRIS_VOXY_INTERFACE.md.
- The wrapper structure has room for `dh_terrain` and `dh_water` programs for Distant Horizons (`LOD_PATH` and `DH_PATH`). These programs do not exist.

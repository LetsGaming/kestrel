# Solane architecture

This file describes the file layout, the pass list, the buffers, the shared interfaces and the checks of the pack. It ends with the steps to add an option, a preset, a pass and a block emitter. The rules for these docs come first.

## Doc rules

- The code is the source of truth. A doc explains why, and how the parts fit together.
- Do not copy values, counts, option lists or line numbers. Name the file or the symbol that holds them. Options, presets and menu: `tools/options.mjs`. Constants: `shaders/`. Checks: `npm run check`.
- A copy that a reader really needs (a table, a measurement, a version) starts with a **Needs maintenance** note. The note says what to update and when.
- Change the doc in the same commit as the code that makes it wrong.
- Delete a doc that no longer describes anything. Fix the links to it.

## Layout

```
shaders/
  settings.glsl          option block (generated) and the derived switches (hand written)
  shaders.properties     presets and menu (generated), blending, images, buffer sizes, program switches
  block.properties       block ids
  item.properties        held item ids (the colored light table)
  entity.properties      entity ids
  lang/en_us.lang        menu text (hand written)
  textures/              blue noise and the two 3D cloud noise textures
  program/               one shared source file for each logical program, and voxy.json
  include/               shared code (see Include layout)
  world0, world-1, world1   thin stage files for the Overworld, the Nether and the End
tools/                   option registry, generators and checks
```

- A program source in `program/` holds the vertex half (`STAGE_VERTEX`) and the fragment half in the same file. `voxy_*.glsl`, `shadowcomp_*.glsl` and `fullscreen.glsl` are the exceptions.
- A stage file in a `world*` folder is hand written. It holds `#version`, `DIMENSION` (0, -1 or 1), the stage macro, `PASS_SCREEN` for full screen passes, the switches for the program, the `DRAWBUFFERS` or `RENDERTARGETS` comment (fragment) or `workGroups` (compute), and one include of `/program/<name>.glsl`.
- The three folders do not hold the same set of files. Only `world0` has `deferred1`, `deferred4`, `prepare`, `shadow`, `shadow_solid`, `shadow_cutout` and `shadowcomp`, `shadowcomp1`, `shadowcomp2`.
- Each program includes `settings.glsl` once, as its first include. The file has no include guard. Iris only treats a `#define` outside conditionals as an option.

### Include layout

> **Needs maintenance.** Update this table and the module owners when you add, move or remove a file under `shaders/include/`.

| Path under `include/` | Content |
|---|---|
| `uniforms.glsl` | the common Iris uniforms, vertex matrices and screen samplers |
| `targets.glsl` | all buffer format and clear directives |
| `gbuffer.glsl` | gbuffer encode and decode, flag bits, normal encoding |
| `math.glsl`, `color.glsl`, `noise.glsl`, `space.glsl` | small shared functions, `SEA_LEVEL`, time wrap helpers, depth and position conversion |
| `atlas_nearest.glsl`, `drift.glsl`, `emitter.glsl`, `entity.glsl`, `foliage_wind.glsl` | surface and vertex features of the gbuffer and shadow programs |
| `compat/labpbr.glsl` | labPBR reader (`COMPAT_LABPBR`) |
| `lighting/` | `surface` (the entry point), `ambient`, `night`, `blocklight`, `lightfield`, `lightshadow`, `shadow`, `screen_sun`, `ao`, `caustics`, `ripples`, `wetness` |
| `sky/` | `sky` (radiance, sun, moon, stars), `celestial` (sun and moon values), `fog`, `nether_fog`, `skymap`, `cloud_wind`, `clouds` |
| `sky/clouds/` | `config`, `weather`, `density`, `shadow`, `light`, `march`, `thin` |
| `post/` | `post_uniforms`, `exposure`, `bloom`, `tonemap`, `taa`, `fxaa`, `vl`, `dimvol`, `nether`, `upsample` |
| `water/` | `optics`, `packed`, `slope`, `surface`, `refract`, `uw_optics`, `uw_surface`, `uw_clear`, `uw_combined`, `uw_view` |
| `water_view.glsl` | umbrella over the view through and under water |
| `ssr.glsl` | screen space reflection on water |

Module owners:

- **Water.** `water/optics.glsl` owns absorption and scatter. `water/slope.glsl` owns the wave field. `water/surface.glsl` shades the water layer from above. `water_view.glsl` includes `uw_optics`, `uw_surface`, `uw_clear`, `uw_combined` and `refract` in that order. `water/uw_view.glsl` holds the screen functions of the view from under water. `water/packed.glsl` owns the channels of colortex11.
- **Sky and fog.** `sky/fog.glsl` owns `fog_apply`. It includes `water/optics.glsl` and `sky/nether_fog.glsl`.
- **Clouds.** `sky/clouds.glsl` is the public interface. It includes the files in `sky/clouds/` in the order `config`, `weather`, `density`, `shadow`, `light`, `march`, `thin`, and holds stubs for the shadow functions when clouds or cloud shadows are off.
- **Post.** Each file in `post/` owns one effect. `post/upsample.glsl` is the depth aware upsample of the reduced size march buffers.
- **Lighting.** `lighting/surface.glsl` combines the other lighting files.

## Pass list

> **Needs maintenance.** This table copies the `world*` folders and the program switches in `shaders/shaders.properties`. Update it when you add, remove, move or switch a pass.

Frame order: shadow, shadowcomp, prepare, opaque gbuffers, deferred, translucent gbuffers, composite, final.

`dims` lists the `DIMENSION` values that have the program. "all" is 0, -1 and 1.

| Iris program | dims | Source | Runs when | Writes |
|---|---|---|---|---|
| `shadow`, `shadow_solid`, `shadow_cutout` | 0 | `shadow.glsl` | always | shadow map, image `lightvoxel` |
| `shadowcomp` | 0 | `shadowcomp_light.glsl` (`LF_PHASE 0`) | `COLORED_LIGHT_ENABLE` | image `lightfield` |
| `shadowcomp1` | 0 | `shadowcomp_light.glsl` (`LF_PHASE 1`) | also `COLORED_LIGHT_QUALITY` | image `lightfield` |
| `shadowcomp2` | 0 | `shadowcomp_lightshadow.glsl` | colored light and `LIGHT_SHADOWS` | image `lightvis` |
| `prepare` | 0 | `prepare_cloudmap.glsl` | clouds and `CLOUD_SHADOWS` | colortex13 |
| `gbuffers_terrain`, `textured_lit`, `block` | all | `gbuffers_opaque.glsl` | always | colortex1, 2 |
| `gbuffers_textured` (world border) | all | `gbuffers_border.glsl` | always | colortex3 (added) |
| `gbuffers_basic` | all | `gbuffers_opaque.glsl` | always | colortex3 with `LITEMATICA_FIX`, else colortex1, 2 |
| `gbuffers_entities` | all | `gbuffers_opaque.glsl` | always | colortex1, 2, 3, 11 |
| `gbuffers_hand` | all | `gbuffers_opaque.glsl` | always | colortex0, 1, 2, 3, 11 |
| `gbuffers_spidereyes` | all | `gbuffers_opaque.glsl` | always | colortex1, 2, 3 |
| `gbuffers_armor_glint`, `damagedblock` | all | `gbuffers_overlay.glsl` | always | colortex2 (blended) |
| `gbuffers_skybasic`, `skytextured`, `clouds` | all | `gbuffers_sky.glsl` | always | nothing (discard) |
| Voxy opaque | all | `voxy_opaque.glsl` | Voxy | colortex1, 2 |
| `deferred` | all | `deferred_ao.glsl` | `AO_QUALITY > 0` | colortex4 |
| `deferred1` | 0 | `deferred_clouds.glsl` | clouds and `CLOUD_QUALITY > 0` | colortex9 |
| `deferred2` | all | `deferred_lighting.glsl` | always | colortex0 |
| `deferred3` | 0 | `deferred_vl.glsl` | `VL_QUALITY > 0` | colortex10 |
| `deferred3` | -1 | `deferred_nethervol.glsl` | `NETHER_ATMOSPHERE >= 3` | colortex10 |
| `deferred3` | 1 | `deferred_dimvol.glsl` | `END_AIR > 0` | colortex10 |
| `deferred4` | 0 | `deferred_skymap.glsl` | `REFLECTIONS > 0` and `WATER_QUALITY >= 1` | colortex12 |
| `gbuffers_water` | all | `gbuffers_translucent.glsl` | always | colortex3, 0, and 11 in dim 0 |
| `gbuffers_hand_water`, `entities_translucent` | all | `gbuffers_translucent.glsl` | always | colortex3, 11 |
| `gbuffers_particles_translucent`, `beaconbeam` | all | `gbuffers_translucent.glsl` | always | colortex3 |
| `gbuffers_weather` | 0 | `gbuffers_weather.glsl` | always | colortex3 |
| `gbuffers_weather` | -1, 1 | `gbuffers_translucent.glsl` | always | colortex3 |
| Voxy translucent | all | `voxy_translucent.glsl` | Voxy | colortex3 |
| `composite` | all | `composite_blend.glsl` | always | colortex0 |
| `composite1` to `composite3` | all | `composite_bloom.glsl` (`BLOOM_PASS 1` to `3`) | always | colortex6 to 8 |
| `composite4` | all | `composite_grade.glsl` | always | colortex2 (display encoded, dithered) |
| `composite5` | all | `composite_taa.glsl` | `EDGE_SMOOTHING > 0` or `EXPOSURE_MODE 1` | colortex5, 3, image `exposurestate` |
| `final` | all | `final.glsl` | always | screen |

The program switches are the `program.<dim>/<name>.enabled = false` lines in `shaders.properties`. `composite4` and `composite5` are `#version 430` in all dimensions. See POST.md for the post passes.

## Buffers

> **Needs maintenance.** The buffer, packed channel and image tables copy `include/targets.glsl`, `shaders/shaders.properties` and the programs. Update them when a buffer, a size, a channel or a reader changes.

`include/targets.glsl` sets all formats and clears. Only `program/final.glsl` includes it, because Iris applies each directive to the whole dimension. The directives stand one per line in multi line block comments, with one block for all dimensions and one for each `DIMENSION` branch that differs. Iris ignores the one line form. The sizes are the `size.buffer.<name>` lines in `shaders.properties`.

A buffer without a clear directive is cleared every frame.

| Target | Format | Size (fraction of the screen) | Cleared | Written by | Read by |
|---|---|---|---|---|---|
| colortex0 | RGBA16F | 1 | yes | `deferred2`, `composite`, `gbuffers_water` (tint), `gbuffers_hand` | `composite`, `composite1`, `composite4`, `composite5` |
| colortex1 | RGBA8 | 1 | yes | opaque gbuffers, Voxy opaque | `deferred`, `deferred2`, and in dim -1 `deferred3`, `composite` |
| colortex2 | RGBA8 | 1 | yes | opaque gbuffers, overlays, Voxy opaque, then `composite4` | `deferred`, `deferred2`, `composite4`, `composite5`, `final`, and in dim -1 `deferred3`, `composite` |
| colortex3 | RGBA16F | 1 | yes | translucent gbuffers, weather, the world border, `gbuffers_basic`, `entities`, `hand`, `spidereyes`, Voxy translucent, then `composite5` | `composite`, `final` |
| colortex4 | RG16F | 0.5 | yes | `deferred` | `deferred2` |
| colortex5 | RGBA16F | 1 | no | `composite5` | `composite5` |
| colortex6 | RGBA16F | 0.5 | yes | `composite1` | `composite2`, `composite4` |
| colortex7 | RGBA16F | 0.125 | yes | `composite2` | `composite3`, `composite4` |
| colortex8 | RGBA16F | 0.03125 | yes | `composite3` | `composite4` |
| colortex9 | RGBA16F | 0.25, 0.3333 or 0.4 by `CLOUD_QUALITY` | no (dim 0) | `deferred1` | `deferred1`, `deferred2` |
| colortex10 | RGBA16F | 0.25, or 0.5 at `VL_QUALITY 2` | dim -1: no; else yes | `deferred3` | `deferred3` (Nether), `composite` |
| colortex11 | RGBA8 (dim 0) | 1 | yes | `gbuffers_water`, hand and entity programs | `composite`, `composite1`, `deferred2` |
| colortex12 | RGBA16F (dim 0) | 0.12, or 0.15 at `REFLECTIONS 2` | no | `deferred4` | `deferred4`, `gbuffers_water`, `composite` |
| colortex13 | R16F (dim 0) | 256 x 256 texels | no | `prepare` | every program that calls the cloud shadow functions |

colortex14 and colortex15 are free, except with the cloud dev switches of `settings.glsl` (both off). With `CLOUD_DEV_REPROJECT`, `deferred1` keeps the cloud distance and wind multiple of each texel in colortex14 (RG16F, size of colortex9). With `CLOUD_DEV_AMORTIZE`, `deferred1_a.csh` also marches 1 texel of 4 into colortex15 (colour in the left half, distance in the right half), and `deferred1` rebuilds colortex9 from it. It is not confirmed that Iris disables `deferred1_a` on its own.

`CLOUD_BUF_DIV` (`sky/clouds.glsl`), `VL_DIV`, `NETHERVOL_DIV` and `DIMVOL_DIV` (`post/`) must match the sizes in `shaders.properties`. `tools/test/properties_macros.test.mjs` checks the pairs and the program switches.

### Packed channels

| Target | rgb or rg | other channels | Owner |
|---|---|---|---|
| colortex0 | linear HDR scene | alpha unused | |
| colortex1 | rg: octahedral world normal | b: block light, a: sky light (see Gbuffer encoding) | `gbuffer.glsl` |
| colortex2, gbuffer | albedo as sampled (sRGB) | a: flag bits | `gbuffer.glsl` |
| colortex2, after `composite4` | display encoded image | a: flag bits with TAA on, else 1 | `composite_grade.glsl` |
| colortex3, translucent | premultiplied color | a: coverage | `gbuffers_translucent.glsl` |
| colortex3, after `composite5` | image to show (TAA or FXAA on) | a: 1 | `composite_taa.glsl` |
| colortex4 | r: AO visibility, g: view depth | the sign of g marks foliage | `lighting/ao.glsl` |
| colortex5 | rgb: TAA history | a: depth code | `post/taa.glsl` |
| colortex9 | premultiplied cloud color | a: transmittance, 1.001 for a texel that was not marched | `deferred_clouds.glsl` |
| colortex10, dim 0 and 1 | in-scattered light | a: capped view depth of the marched texel | `post/vl.glsl`, `post/dimvol.glsl` |
| colortex10, dim -1 | in-scattered light | a: optical depth | `post/nether.glsl` |
| colortex11 | rg: 0.5 plus water slope (0 means no water), b: sky reflection weight | a: hand mask | `water/packed.glsl` |
| colortex12 | sky radiance by direction | a: 1 valid, 0 stale | `sky/skymap.glsl` |
| colortex13 | r: cloud coverage | | `sky/clouds/shadow.glsl` |
| `exposurestate` | rg: 16 bit log2 gain, b: unused | a: 1 valid | `post/exposure.glsl` |

### Images and textures

| Name | Size | Content |
|---|---|---|
| `lightvoxel` | 128 x 64 x 128, R8UI, cleared every frame | voxel codes, written by the shadow vertex stage |
| `lightfield` | 128 x 64 x 128, RGBA8 | rgb hue, a level; sampled as `lightfieldTex` |
| `lightvis` | 128 x 64 x 128, RGBA8 | light direction and shadow factor; sampled as `lightvisTex` |
| `exposurestate` | 1 x 1, RGBA8, never cleared | adaptive exposure state; written by one fragment of `composite5` when `EXPOSURE_MODE` is 1 |
| `noisetex` | `textures/blue_noise.png` | blue noise |
| `cloud_shape3d`, `cloud_detail3d` | 64 and 32 cubed | 3D cloud noise (`texture.deferred.*`) |

## Interfaces

### Gbuffer encoding

`include/gbuffer.glsl`:

- `encode_gbuffer(n_world, lm, albedo, ao, material, flags, out c1, out c2)`
- `decode_gbuffer(c1, c2, out n_world, out lm, out albedo, out ao, out material, out flags)`
- `gb_normal(c1)` and `gb_flags(c2.a)` for a pass that needs one field.

Normals are in world space. Voxy normals come from `lod_face_normal(face)`. Vanilla AO stays in the vertex color (`separateAo = false`), so `ao` is not stored and decodes as 1. With `COMPAT_LABPBR`, block and sky light use 6 bits each and the low 2 bits of both bytes carry a 4 bit material value. Without it, the material is not stored and the light values keep 8 bits.

### Gbuffer flag bits

The flags are in the alpha byte of colortex2, stored as `float(flags & 255) / 255.0`. The defines are at the top of `include/gbuffer.glsl`.

> **Needs maintenance.** Update this table when a `GB_FLAG_*` define changes.

| Bit | Value | Define | Meaning |
|---|---|---|---|
| 0 | 1 | `GB_FLAG_ENTITY` | entities (TAA and AO masks) |
| 1 | 2 | `GB_FLAG_HAND` | hand |
| 2 | 4 | `GB_FLAG_EMISSIVE` | the albedo is added once as light |
| 3 | 8 | `GB_FLAG_FOLIAGE` | block ids 101 to 113 |
| 4 | 16 | `GB_FLAG_LOD` | Voxy and other LOD pixels |
| 5 | 32 | none | free |
| 6 | 64 | `GB_FLAG_METAL` | labPBR metal |
| 7 | 128 | `GB_FLAG_EMITTER` | strong emitter, HDR boost |
| 8 | 256 | `GB_FLAG_NO_SHADOW` | not stored; ORed in before `light_surface` to skip shadow lookups |

### Uniforms

`include/uniforms.glsl` declares the uniforms that most programs share, the vertex matrices under `STAGE_VERTEX` and the samplers colortex0 to 3 and depthtex0, 1 under `PASS_SCREEN`. It is not the only place: `post/post_uniforms.glsl` declares the previous frame uniforms and colortex5, and many includes and programs declare the uniforms and samplers that only they use. A uniform that two files can declare needs a guard (see `FW_TIME_DECLARED` for `frameTimeCounter`).

Under Voxy (`LOD_PATH`), the pack must not declare the uniforms listed in `program/voxy.json`, because Voxy declares them. `tools/check_voxy.mjs` compiles this case.

### Lighting, fog and sky

- `light_surface(albedo, n_world, lm, ao, flags, rel, ...)` in `lighting/surface.glsl`. `albedo` is linear. `rel` is camera relative.
- `shadow_visibility(rel, n, l, sky_lm, flags)` in `lighting/shadow.glsl`. See SHADOWS.md.
- `sky_ambient(n, sky_lm)` in `lighting/ambient.glsl`.
- `block_light(...)` in `lighting/blocklight.glsl`.
- `fog_apply(color, pos, dir)` in `sky/fog.glsl`. `pos` is camera relative, `dir` is normalized. Both are in world space.
- `sky_radiance(dir)` (analytic, no LUT) and `sun_disk(dir)` (sun, moon, stars) in `sky/sky.glsl`.
- `cloud_layer(dir, sky)` and `cloud_shadow_at(rel, max_s)` through `sky/clouds.glsl`.

### Noise and time

- `blue(px, frame)` (fragment only) reads `noisetex` with a golden ratio offset per frame. `hash12` and `hash_u` are in `noise.glsl`.
- `frameTimeCounter` wraps at 3600 s. Use `wrap_rate` for a sine of time, or blend two time bases with `wrap_time` and `wrap_weight` (`math.glsl`).

## Lightfield window size

> **Needs maintenance.** Update this section when the window size changes.

The colored light window has 128 x 64 x 128 cells. It is centered on `floor(cameraPosition)` and addressed as a torus: `index = cell & LF_MASK`. Several files hold the size as a literal. If you change one value and not the others, some cells are never visited or a write goes outside the image. The masks need powers of two.

| File | What it holds | Value |
|---|---|---|
| `shaders/shaders.properties` | image sizes of `lightfield`, `lightvoxel`, `lightvis` | `128 64 128` |
| `shaders/include/lighting/lightfield.glsl` | `LF_SIZE`, `LF_HALF`, `LF_MASK` | `ivec3(128, 64, 128)`, `ivec3(64, 32, 64)`, `ivec3(127, 63, 127)` |
| `shaders/world0/shadowcomp.csh`, `shadowcomp1.csh`, `shadowcomp2.csh` | `workGroups` | `ivec3(8, 8, 16)` |
| `shaders/program/shadowcomp_light.glsl`, `shadowcomp_lightshadow.glsl` | `local_size` | 8 x 8 x 8 |

The compute programs use a checkerboard: `w = (2 * g.x + sx, g.y, g.z)`. For this reason, x covers `2 * 8 * 8 = 128`, y covers `8 * 8 = 64` and z covers `16 * 8 = 128`.

COLORED_LIGHT.md and LIGHT_SHADOW_VOLUME.md refer to this section. No value of `COLORED_LIGHT_DISTANCE` may exceed `LF_HALF` in x and z.

## Dimensions and LOD

- `DIMENSION` 0 takes the sun and moon from `sunPosition`.
- `DIMENSION` -1 has no direct light.
- `DIMENSION` 1 uses a fixed purple key light and its own sky.
- The shadow map and the colored light field exist in dimension 0 only.
- Each world folder has a `voxy.json` that includes `program/voxy.json`, and two wrappers for the Voxy programs. The LOD gbuffers write the gbuffer targets with the LOD flag. See IRIS_VOXY_INTERFACE.md.
- There are no Distant Horizons programs.

## Option registry

`tools/options.mjs` is the only place that defines an option, a preset and the menu. `tools/gen_options.mjs --write` generates:

- the block between `// BEGIN generated options` and `// END generated options` in `shaders/settings.glsl`;
- the block between `# BEGIN generated menu` and `# END generated menu` in `shaders/shaders.properties` (profile lines, screens, sliders).

Do not edit a generated block. The derived switches below the options block in `settings.glsl` and the language file are hand written. The header of `tools/options.mjs` lists the keys of an option.

Option names use upper snake case. The prefix names the area, for example `CLOUD_`, `WATER_`, `UNDERWATER_`, `GRADE_`, `SHADOW_`, `NETHER_`, `END_`.

`PROFILES` names the presets and `DEFAULT_PROFILE` names the one that equals the defaults. Each preset line sets every option except the accessibility ones.

## Checks

The checks need no GPU and no game. The compile checks need `glslang` (on `PATH`, in `GLSLANG`, or in `~/tools/glslang/bin`). The identity gate and `check_pack_files` need git.

```
npm run check
```

It runs, in this order:

| Step | What it proves |
|---|---|
| `npm test` | the tool tests, including the pairing of buffer sizes and program switches |
| `node tools/check_options.mjs --strict` | options, presets, screens and language file agree |
| `node tools/gen_options.mjs --check` | the generated blocks match the registry |
| `node tools/check_glsl.mjs` | every program compiles |
| `node tools/check_voxy.mjs` | the Voxy programs compile with the Voxy header |
| `node tools/check_pack_files.mjs` | no file under `shaders/` is untracked or ignored, and each referenced texture exists |

For a change that must not alter behaviour, compare two trees. Make the base copy before the change:

```
mkdir -p <base-dir>
git archive HEAD shaders | tar -x -C <base-dir>
node tools/compiled_identity.mjs --a <base-dir> --b .
```

The gate compiles each program of both trees to optimised SPIR-V and compares it, with the render targets, buffer directives, properties files and option list. Exit code 0 means no difference. The default `--tier fast` uses the defaults and the presets. `--tier full` also tries every value of every option, one at a time, and takes much longer. `--set NAME=VALUE` fixes an option for the run.

The gate cannot prove that Iris reads a moved directive, and it compares `workGroups` as a union over the compute programs. No check starts the game. Test a change to passes, buffers or directives in the game, in all three dimensions, and read the Iris log.

## How to add an option

1. Add an entry to a group in `tools/options.mjs`. All values are strings:
   ```js
   { name: 'WATER_EXAMPLE', def: '1', values: '0 1', profiles: { LOW: '0' } },
   ```
2. Put the name on a screen in `SCREENS`, or set `hidden: true`. Add `slider: true` for a slider.
3. Write the generated blocks:
   ```
   node tools/gen_options.mjs --write
   ```
4. Print the missing language keys, then add them with text to `shaders/lang/en_us.lang`:
   ```
   node tools/gen_options.mjs --skeleton
   ```
   `check_options` limits the tooltip length (`TIP_LENGTH`) and the title length (`MAX_TITLE`). A tooltip ends with `Cost: none.`, `Cost: low.`, `Cost: medium.` or `Cost: high.`. The tooltip of a slider says which end is more (Higher, Lower, Lowest or Highest).
5. Use the option in the shader code.
6. If the option switches a pass or sizes a buffer, add the `#if` block in `shaders/shaders.properties` (outside the generated menu).
7. A new `SHADOW_DISTANCE` or `SHADOW_QUALITY` value also needs a branch in the `shadowDistance` and `shadowIntervalSize` ladders of `include/lighting/shadow.glsl`.
8. Run `npm run check`.

## How to add a preset

1. In `tools/options.mjs`, add the name to `PROFILES`. Add it at the end: `PROFILE_ID` is the index in this list, so an insert renumbers the other presets and their `value.PROFILE_ID.*` language keys.
2. Add `profiles: { NAME: 'value' }` entries to each option where the preset differs from the default. `PROFILE_ID` needs no entry.
3. Write the generated blocks and print the missing keys:
   ```
   node tools/gen_options.mjs --write
   node tools/gen_options.mjs --skeleton
   ```
4. Add `profile.NAME` and `value.PROFILE_ID.<index>` to `shaders/lang/en_us.lang`.
5. Run `npm run check`. The `<profile>` item of the menu and the identity gate pick up the new preset from the generated lines.

Manual: check the text of `profile.comment`, the preset descriptions in PLAYER_GUIDE.md, and the performance of the preset in the game.

## How to add a pass

1. Write `shaders/program/<name>.glsl` with a `STAGE_VERTEX` half (full screen passes include `/program/fullscreen.glsl`) and a fragment half. Include `/settings.glsl` first.
2. Add the stage files `<program>.vsh` and `<program>.fsh` (or `.csh`) to each world folder that runs the pass. Copy the files of a similar pass. For example, `world0/deferred4.fsh`:
   ```glsl
   #version 430 core
   #define DIMENSION 0
   #define STAGE_FRAGMENT
   #define PASS_SCREEN
   /* RENDERTARGETS: 12 */
   #include "/program/deferred_skymap.glsl"
   ```
3. For a new buffer, add its format (and clear rule) to a block comment in `include/targets.glsl`, one directive per line.
4. In `shaders/shaders.properties`, add `size.buffer.colortexN` if the buffer is not full size, and `program.world<d>/<name>.enabled = false` for the settings that turn the pass off.
5. If a shader macro decides the same thing as a line from step 4, add the pair to `tools/test/properties_macros.test.mjs`.
6. Track the new files (`check_pack_files` fails on an untracked file under `shaders/`) and check:
   ```
   git add shaders
   npm run check
   ```
7. Start the game and test each dimension that has the pass. Update the tables in this file.

## How to add a block emitter

The first block ids of `shaders/block.properties` are the colored light table. The ids are contiguous. `LF_TABLE_COUNT` is the last id. The ids from `LF_WIRE_FIRST` are the redstone block and wire, which `COLORED_LIGHT_REDSTONE_WIRE 0` cuts off as one range at the end (both defines are in `include/lighting/lightfield.glsl`). A new ordinary emitter therefore goes before them: it takes the id `LF_WIRE_FIRST` and the wire ids move up by one. Ids must stay below `LF_VOXEL_GENERIC`.

1. `shaders/block.properties`: add `block.<id> = minecraft:<name>`, renumber the wire lines and update the header comment.
2. `shaders/item.properties`: add the same id for the held item, if the block has an item.
3. `shaders/include/lighting/lightfield.glsl`: insert the color in `LF_EMIT_COLOR` and the vanilla light level in `LF_EMIT_LEVEL` at the index of the id, raise both array sizes, `LF_TABLE_COUNT` and `LF_WIRE_FIRST`.
4. `shaders/include/emitter.glsl`: update the upper id limit in `block_emitter_flags`, and add the id to one class: whole block glow, softer glow, lit face only, or masked bright texels. Without a class the block lights its surroundings but does not glow itself.
5. Run `npm run check`, then test the block in the game, placed and held, with `COLORED_LIGHT_REDSTONE_WIRE` on and off.

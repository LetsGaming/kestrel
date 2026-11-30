# Iris and Voxy interface facts used by KESTREL

This file lists the Iris and Voxy API facts that the pack follows: names, fields and required entry points.

> **Needs maintenance.** These facts depend on the Iris and Voxy versions, not on this repository. Check them after an update of Iris, Voxy or Minecraft. The tested versions are in [PERFORMANCE.md](PERFORMANCE.md#method).

## Iris

- Gbuffer vertex shaders use the core style attributes `vaPosition`, `vaColor`, `vaUV0` and `vaUV2`. They use the uniforms `modelViewMatrix`, `projectionMatrix`, `chunkOffset`, `gtexture` and `lightmap`. Fullscreen programs use `vaPosition` mapped with `step`.
- `/* DRAWBUFFERS:12 */` and `/* RENDERTARGETS: 12 */` comments select the outputs.
- Render targets use RGBA8 by default. To set a format, write `const int colortexNFormat = ...;` in a multi-line comment block. See ARCHITECTURE.md. These tokens are not valid as live code in a fragment shader.
- Custom images and compute shaders need `iris.features.required = CUSTOM_IMAGES COMPUTE_SHADERS` in `shaders.properties`. Without it, the pack fails to load and Iris falls back to no shader.
- When a pack fails to load, the game runs without a shader. Check the log for compile errors.
- A pack needs gbuffers programs. Without them, terrain does not render.
- A compute stage in `shadowcomp` needs a shadow program in the same pack. Without one, the dispatch did not run in our tests.

## Voxy programs

- A pack provides `voxy.json`, `voxy_opaque.glsl` and `voxy_translucent.glsl` in each world folder (`world0`, `world-1`, `world1`). These are thin files that include shared program code.
- The Iris preprocessor processes `voxy.json`. It can include `settings.glsl` if a string field that the pack does not use wraps the include. `settings.glsl` has text that is not JSON.
- `voxy.json` has these fields:
  - `version`: 1.
  - `excludeLodsFromVanillaDepth`: boolean.
  - `opaqueDrawBuffers`: the colortex indices that the opaque program writes.
  - `translucentDrawBuffers`: the same for the translucent program.
  - `blending`: a map from draw buffer index to a blend string. The index -1 means the default. A blend string is `"off"` or, for example, `"ONE ONE_MINUS_SRC_ALPHA ONE ONE_MINUS_SRC_ALPHA"`.
  - `taaOffset`: the body of a GLSL expression that returns the jitter. KESTREL does not set it.
  - `useViewportDims`
  - `renderScale`
  - `uniforms`: the Iris uniform names that the Voxy programs may read. The list of this pack is in `shaders/program/voxy.json`.
- The fragment entry point is `void voxy_emitFragment(VoxyFragmentParameters parameters)`. The pack uses these parameter fields:
  - `sampledColour`: the rgba texture sample.
  - `tinting`: the color of the vertex.
  - `face`: a uint. `face >> 1` is the axis (0 y, 1 z, 2 x). `face & 1` is the sign.
  - `customId`: a uint block id from the block mapping of the pack. It starts at 10000.
  - `lightMap`: a vec2 with block light and sky light.
- The fragment writes its outputs with `layout(location = n) out` to the draw buffers that the json lists.
- LOD pixels have the sampled color and no other texture atlas detail. They have no normal for each pixel. The pack derives the normal from `face`.
- `viewWidth` and `viewHeight` can be invalid in Voxy programs. Use `useViewportDims` or a constant.

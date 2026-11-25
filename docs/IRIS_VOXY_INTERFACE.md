# Iris and Voxy interface facts used by KESTREL

This file lists the Iris and Voxy API facts (names, fields, required entry points) that the pack follows.

## Iris (1.11.x, Minecraft 26.3)

- Gbuffer vertex shaders use the core style attributes `vaPosition`, `vaColor`, `vaUV0`, `vaUV2` and the uniforms `modelViewMatrix`, `projectionMatrix`, `chunkOffset`, `gtexture`, `lightmap`. Fullscreen programs use `vaPosition` mapped with `step`.
- `/* DRAWBUFFERS:12 */` comments select outputs. Render targets default to RGBA8. Formats are set with `const int colortexNFormat = ...;` inside a multi-line comment block (see ARCHITECTURE.md). The tokens are not valid as live code in a fragment shader.
- Custom images and compute shaders need `iris.features.required = CUSTOM_IMAGES COMPUTE_SHADERS` in `shaders.properties`. Without it the pack fails to load and Iris falls back to no shader.
- A pack that fails to load runs the game without any shader. Check the log for compile errors.
- A pack needs gbuffers programs. Without them terrain does not render.
- A compute stage in `shadowcomp` needs a shadow program in the same pack. Without one, the dispatch was not seen to run.

## Voxy programs

- A pack provides `voxy.json` and `voxy_opaque.glsl`, `voxy_translucent.glsl` per world folder (`world0`, `world-1`, `world1`) as thin files that include shared program code.
- `voxy.json` is run through the Iris preprocessor, so it can include `settings.glsl` if that file is wrapped in an unused string field (`settings.glsl` contains non JSON text).
- Fields: `version` (1), `excludeLodsFromVanillaDepth` (bool), `opaqueDrawBuffers` (list of colortex indices written by the opaque program), `translucentDrawBuffers`, `blending` (map from draw buffer index, -1 meaning default, to a blend string such as "off" or "ONE ONE_MINUS_SRC_ALPHA ONE ONE_MINUS_SRC_ALPHA"), `taaOffset` (a GLSL expression body returning the jitter; KESTREL does not set it), `useViewportDims`, `renderScale`, `uniforms` (list of Iris uniform names the Voxy programs may read, for example gbufferModelView, gbufferProjection, shadowModelView, cameraPosition, frameCounter, sunAngle, rainStrength, worldTime, moonPhase, near, far).
- The fragment entry point is `void voxy_emitFragment(VoxyFragmentParameters parameters)`. Parameter fields used: `sampledColour` (rgba texture sample), `tinting` (per vertex color), `face` (uint; `face >> 1` is the axis 0 y, 1 z, 2 x and `face & 1` the sign), `customId` (uint block id from the pack's block mapping, 10000 based), `lightMap` (vec2 block and sky light). Outputs are written with `layout(location = n) out` to the draw buffers listed in the json.
- LOD pixels have no texture atlas detail beyond the sampled colour and no per pixel normal. The pack derives the normal from `face`.
- `viewWidth` and `viewHeight` may be invalid in Voxy programs. Use `useViewportDims` or a constant instead.

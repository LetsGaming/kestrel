#include "/settings.glsl"
#include "/include/gbuffer.glsl"
#if EMITTER_GLOW > 0
#include "/include/emitter.glsl"
#endif

layout(location = 0) out vec4 out_c1;
layout(location = 1) out vec4 out_c2;

void voxy_emitFragment(VoxyFragmentParameters parameters) {
  vec4 col = parameters.sampledColour * parameters.tinting;
  if (col.a < 0.1) {
    discard;
  }
  vec4 c1;
  vec4 c2;
  int flags = GB_FLAG_LOD;
#if EMITTER_GLOW > 0
  // Voxy hands the id of block.properties as it is.
  flags |= block_emitter_flags(int(parameters.customId), col.rgb);
#endif
  encode_gbuffer(lod_face_normal(parameters.face), clamp(parameters.lightMap, 0.0, 1.0), col.rgb, 1.0, 0,
                 flags, c1, c2);
  out_c1 = c1;
  out_c2 = c2;
}

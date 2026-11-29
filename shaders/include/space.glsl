#ifndef INCLUDE_SPACE
#define INCLUDE_SPACE 1

vec3 view_pos_from_depth(vec2 uv, float depth) {
  vec4 ndc = vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
  vec4 v = gbufferProjectionInverse * ndc;
  return v.xyz / v.w;
}

// Camera relative world position (world axes, origin at the camera).
vec3 view_to_world_rel(vec3 view_pos) {
  return (gbufferModelViewInverse * vec4(view_pos, 1.0)).xyz;
}

vec3 view_dir_to_world(vec3 d) {
  return mat3(gbufferModelViewInverse) * d;
}

#ifdef PASS_SCREEN
// One depth for vanilla and LOD geometry. Voxy renders into the vanilla depth; a Distant Horizons path
// merges its own depth texture here behind DH_PATH.
float combined_depth(ivec2 px) {
  return texelFetch(depthtex0, px, 0).r;
}

// A translucent surface closer than this many blocks counts as the first person arm.
#define HAND_COVER_DIST 1.5

// Where a near translucent draw (the first person arm, drawn by the translucent entity program) covers the pixel,
// colortex1 and 2 still hold the surface behind it, so the lighting pass needs the opaque depth there.
float lighting_depth(ivec2 px, vec2 uv) {
  float d0 = texelFetch(depthtex0, px, 0).r;
  float d1 = texelFetch(depthtex1, px, 0).r;
  if (d0 < d1 && length(view_pos_from_depth(uv, d0)) < HAND_COVER_DIST) {
    return d1;
  }
  return d0;
}
#endif

#endif

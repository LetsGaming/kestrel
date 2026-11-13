#ifndef INCLUDE_LIGHTSHADOW
#define INCLUDE_LIGHTSHADOW 1

#include "/include/lighting/lightfield.glsl"

// Block light shadow volume (High tier prototype, docs/LIGHT_SHADOW_VOLUME.md). lightvis is RGBA8 over the same
// 128 x 64 x 128 torus window as lightfield: rgb = direction toward the light * confidence * 0.5 + 0.5,
// a = shadow factor (visibility times contact darkening), a = 0 marks an opaque voxel, an air voxel is never below 0.04.

#if defined(LF_ACTIVE) && LIGHT_SHADOWS == 1
#define LS_ACTIVE 1
#define LS_STEPS 5
#define LS_SHADOW_DEPTH 0.92
#define LS_CONTACT 0.75
#define LS_FACING_FLOOR 0.15
#endif

#if defined(LS_ACTIVE) && defined(STAGE_FRAGMENT) && !defined(LOD_PATH)
#define LS_SAMPLE 1
uniform sampler3D lightvisTex;

vec4 ls_debug_raw(vec3 rel, vec3 n) {
  vec3 cam = floor(cameraPosition);
  vec3 p = rel + (cameraPosition - cam) + n * 0.55;
  return texelFetch(lightvisTex, (ivec3(floor(p)) + ivec3(cam)) & LF_MASK, 0);
}

// Multiplier in 0.1 to 1 for the block light of a surface: 1 where the volume has no data or at the window edge.
float ls_shadow(vec3 rel, vec3 n) {
  vec3 cam = floor(cameraPosition);
  vec3 p = rel + (cameraPosition - cam) + n * 0.55;
  vec3 q = abs(p) / vec3(LF_HALF);
  float e = max(q.x, max(q.y, q.z));
  float t = clamp((e - 0.5) * 2.0, 0.0, 1.0);
  float fade = 1.0 - t * t;
  if (fade <= 0.0) {
    return 1.0;
  }
  vec3 g = p - 0.5;
  vec3 i0f = floor(g);
  vec3 f = g - i0f;
  ivec3 c0 = ivec3(i0f) + ivec3(cam);
  ivec3 origin = ivec3(cam) - LF_HALF;
  vec3 dsum = vec3(0.0);
  float vsum = 0.0;
  float wsum = 0.0;
  for (int i = 0; i < 8; i++) {
    ivec3 o = ivec3(i & 1, (i >> 1) & 1, (i >> 2) & 1);
    ivec3 c = c0 + o;
    ivec3 w = c - origin;
    if (any(lessThan(w, ivec3(0))) || any(greaterThanEqual(w, LF_SIZE))) {
      continue;
    }
    vec3 wt3 = mix(vec3(1.0) - f, f, vec3(o));
    vec4 s = texelFetch(lightvisTex, c & LF_MASK, 0);
    float wt = wt3.x * wt3.y * wt3.z * step(0.001, s.a);
    dsum += (s.rgb - 0.5) * 2.0 * wt;
    vsum += s.a * wt;
    wsum += wt;
  }
  if (wsum <= 0.0001) {
    return 1.0;
  }
  vec3 d = dsum / wsum;
  float vis = vsum / wsum;
  float conf = length(d);
  float facing = conf > 0.01 ? dot(n, d / conf) : 0.0;
  float lit = mix(LS_FACING_FLOOR, 1.0, clamp(facing * 0.7 + 0.3, 0.0, 1.0));
  float res = vis * mix(1.0, lit, min(conf, 1.0));
  return mix(1.0, res, fade);
}
#endif

#endif

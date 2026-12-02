#ifndef INCLUDE_SCREEN_SUN
#define INCLUDE_SCREEN_SUN 1

// Screen space sun occlusion. Only the deferred lighting pass defines SCREEN_SUN_ACTIVE: both functions read the
// depth buffer at the pixel being shaded (gl_FragCoord), so they cannot run in the forward programs.
#include "/include/noise.glsl"

#define CONTACT_STEPS 7
#define CONTACT_LENGTH 1.0
#define CONTACT_MAX_DIST 60.0
#define CONTACT_STRENGTH 0.85
#define FAR_SUN_STRENGTH 0.7

// Projects the view space point p and reads the scene depth there in blocks. Returns false when p is off screen,
// behind the camera or on sky.
bool screen_scene_z(vec3 p, vec2 res, out float scene_z) {
  scene_z = 0.0;
  if (p.z > -0.05) {
    return false;
  }
  vec4 c = gbufferProjection * vec4(p, 1.0);
  vec2 uv = c.xy / c.w * 0.5 + 0.5;
  if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
    return false;
  }
  ivec2 q = clamp(ivec2(uv * res), ivec2(0), ivec2(res) - 1);
  float d = combined_depth(q);
  if (d >= 1.0) {
    return false;
  }
  scene_z = -view_pos_from_depth(uv, d).z;
  return true;
}

// 1 means lit, lower means the short ray toward the light hits a nearby surface. Thickness grows with distance so thin geometry does not cast long streaks.
float contact_shadow(vec3 n_world, vec3 l_dir) {
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 px = ivec2(gl_FragCoord.xy);
  float depth = combined_depth(px);
  if (depth >= 1.0) {
    return 1.0;
  }
  vec3 vp = view_pos_from_depth(taa_unjitter_uv((vec2(px) + 0.5) / res), depth);
  float dist = length(vp);
  if (dist > CONTACT_MAX_DIST) {
    return 1.0;
  }
  vec3 ld = mat3(gbufferModelView) * l_dir;
  vec3 nv = mat3(gbufferModelView) * n_world;
  vec3 origin = vp + nv * (0.02 + 0.002 * dist);
  float bias = 0.03 + 0.004 * dist;
  float thick = 0.15 + 0.02 * dist;
  float jit = blue(px, noise_frame());
  float hit = 0.0;
  for (int i = 0; i < CONTACT_STEPS; i++) {
    float t = 0.05 + (float(i) + jit) / float(CONTACT_STEPS) * CONTACT_LENGTH;
    vec3 p = origin + ld * t;
    float sz;
    if (!screen_scene_z(p, res, sz)) {
      continue;
    }
    float diff = -p.z - sz;
    if (diff > bias && diff < thick) {
      hit = 1.0;
      break;
    }
  }
  return 1.0 - CONTACT_STRENGTH * hit;
}

// Sun occlusion proxy for far terrain: four depth taps along the light direction, spread in proportion to the
// distance of the pixel, so the screen footprint is the same at any range. A tap counts when the depth buffer
// holds a surface just in front of the ray point.
float far_sun_occlusion(vec3 n_world, vec3 l_dir) {
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 px = ivec2(gl_FragCoord.xy);
  float depth = combined_depth(px);
  if (depth >= 1.0) {
    return 1.0;
  }
  vec3 vp = view_pos_from_depth(taa_unjitter_uv((vec2(px) + 0.5) / res), depth);
  float dist = length(vp);
  vec3 ld = mat3(gbufferModelView) * l_dir;
  vec3 nv = mat3(gbufferModelView) * n_world;
  vec3 origin = vp + nv * (0.01 * dist);
  float jit = blue(px + ivec2(31, 17), noise_frame());
  float hit = 0.0;
  for (int i = 0; i < 4; i++) {
    float f = (0.004 + 0.07 * pow(float(i + 1) * 0.25, 2.0)) * (0.8 + 0.4 * jit);
    float t = f * dist;
    vec3 p = origin + ld * t;
    float sz;
    if (!screen_scene_z(p, res, sz)) {
      continue;
    }
    float diff = -p.z - sz;
    float w = smoothstep(0.004 * dist, 0.012 * dist, diff) * (1.0 - smoothstep(0.35 * t + 0.01 * dist, 0.9 * t + 0.02 * dist, diff));
    hit = max(hit, w);
  }
  return 1.0 - FAR_SUN_STRENGTH * hit;
}

#endif

#ifndef INCLUDE_CLOUDS_SHADOW
#define INCLUDE_CLOUDS_SHADOW 1

// The cloud shadow map: written by the prepare pass (CS_MAP_WRITE), read everywhere else.

#include "/include/sky/sky.glsl"
#include "/include/sky/cloud_wind.glsl"
#include "/include/sky/clouds/config.glsl"
#include "/include/sky/clouds/weather.glsl"

#ifdef CS_MAP_ON
// Cloud shadow map. A square of CSM_SIZE texels over CSM_WIDTH blocks in the cloud plane (world xz), centred on the camera
// and snapped to the texel grid, so a texel always stays at the same world position and the shadows cannot swim. It is
// written once per frame by the prepare pass (program/prepare_cloudmap.glsl) into colortex13. r is the visible coverage the
// sky multiplies into the density. Reader: cloud_shadow_opacity. Wind and time are the sky's, so the
// shadows move with the clouds.
const float CSM_SIZE = 256.0;
const float CSM_WIDTH = 3072.0;
const float CSM_TEXEL = CSM_WIDTH / CSM_SIZE;
const float CSM_PLANE = 0.3;

vec2 cloud_shadow_map_origin() {
  return floor(cameraPosition.xz / CSM_TEXEL) * CSM_TEXEL;
}

// Share of the sun that can be shadowed by a cloud: 0 at a low sun and in rain. Every reader of the map returns before the fetch
// where it is 0, and the pass that writes the map skips the march there.
float cloud_shadow_gate() {
  return smoothstep(CS_SUN_A, CS_SUN_B, sun_dir_world().y) * (1.0 - cloud_state().rain);
}

#ifdef CS_MAP_WRITE
vec4 cloud_shadow_map_texel(ivec2 px) {
  vec2 xz = cloud_shadow_map_origin() + (vec2(px) + 0.5 - 0.5 * CSM_SIZE) * CSM_TEXEL;
  vec2 sl = cloud_slab();
  vec2 wxz = xz + CLOUD_WIND_DIR * (0.04 * CSM_PLANE * sl.y);
  float cov = smoothstep(0.02, 0.5, cloud_weather_lod(wxz, frameTimeCounter, CLOUD_SHADOWS > 1 ? 2 : 1).x);
  return vec4(cov, 0.0, 0.0, 0.0);
}
#else
uniform sampler2D colortex13;

// Map value under a camera relative position rel, 0 (no cloud) to 1 (full shadow before the strength). It carries the
// edge fade of the map and the gate for points above the cloud plane, but no sun or rain gate. The point is carried
// along the sun to the cloud plane, with the curved layer taken into account in two steps.
float cloud_shadow_opacity(vec3 rel) {
  vec3 l = sun_dir_world();
  vec3 p = cameraPosition + rel;
  vec2 sl = cloud_slab();
  float plane = sl.x + CSM_PLANE * sl.y;
  float below = 1.0 - smoothstep(plane, sl.x + sl.y, p.y);
  if (below <= 0.0) {
    return 0.0;
  }
  float mu = max(l.y, 0.05);
  vec2 xz = p.xz;
  vec2 d = p.xz - cameraPosition.xz;
  for (int i = 0; i < 2; i++) {
    xz = p.xz + l.xz * ((plane - dot(d, d) * (0.5 / CLOUD_EARTH_R) - p.y) / mu);
    d = xz - cameraPosition.xz;
  }
  vec2 f = (xz - cloud_shadow_map_origin()) * (1.0 / CSM_TEXEL) + 0.5 * CSM_SIZE - 0.5;
  vec2 e = abs(f + 0.5 - 0.5 * CSM_SIZE) * (1.0 / CSM_SIZE);
  float edge = 1.0 - smoothstep(0.38, 0.5, max(e.x, e.y));
  if (edge <= 0.0) {
    return 0.0;
  }
  ivec2 i0 = ivec2(floor(f));
  vec2 w = f - vec2(i0);
  ivec2 hi = ivec2(int(CSM_SIZE) - 1);
  float a = texelFetch(colortex13, clamp(i0, ivec2(0), hi), 0).r;
  float b = texelFetch(colortex13, clamp(i0 + ivec2(1, 0), ivec2(0), hi), 0).r;
  float c = texelFetch(colortex13, clamp(i0 + ivec2(0, 1), ivec2(0), hi), 0).r;
  float g = texelFetch(colortex13, clamp(i0 + ivec2(1, 1), ivec2(0), hi), 0).r;
  float m = mix(mix(a, b, w.x), mix(c, g, w.x), w.y);
  return m * below * edge;
}

#endif

#ifndef CS_MAP_WRITE
// Share of the sun that passes the cloud layer above the point at camera relative position rel (1 means no shadow).
// max_s is the strongest shadow. No shadow at a low sun or in rain.
float cloud_shadow_at(vec3 rel, float max_s) {
  float k = cloud_shadow_gate();
  if (k <= 0.0) {
    return 1.0;
  }
  return 1.0 - max_s * k * cloud_shadow_opacity(rel);
}

float cloud_ground_shadow(vec3 rel) {
  return cloud_shadow_at(rel, CLOUD_SHADOW_STRENGTH);
}
#endif
#endif

#endif

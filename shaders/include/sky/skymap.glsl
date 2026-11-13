#ifndef INCLUDE_SKYMAP
#define INCLUDE_SKYMAP 1

// Sky direction map for the water reflection: sky, haze, sun, moon and clouds for every direction of the upper
// hemisphere, in world space, written once per frame into colortex12 by the pass deferred4 (program/deferred_skymap.glsl).
// Layout: a disc in the texture. Radius r = 1 - y^SKYMAP_Q, with y the world up component of the direction, so the zenith
// is the center and the horizon is the rim; the angle is the azimuth of the direction (world x and z). The exponent packs
// more texels near the horizon, where the cloud detail is small and where water reflects most. Texels outside the disc
// hold the horizon color.

#if DIMENSION == 0 && REFLECTIONS > 0 && WATER_QUALITY >= 1 && !defined(LOD_PATH)
#define SKYMAP_ACTIVE 1

#include "/include/math.glsl"

const float SKYMAP_Q = 0.6;

vec2 skymap_uv(vec3 d) {
  float y = clamp(d.y, 0.0, 1.0);
  float r = 1.0 - pow(y, SKYMAP_Q);
  float hl = length(d.xz);
  vec2 p = hl > 0.00001 ? d.xz * (r / hl) : vec2(0.0);
  return p * 0.5 + 0.5;
}

vec3 skymap_dir(vec2 uv) {
  vec2 p = uv * 2.0 - 1.0;
  float r = min(length(p), 1.0);
  float y = pow(1.0 - r, 1.0 / SKYMAP_Q);
  float hz = sqrt(max(1.0 - y * y, 0.0));
  vec2 h = r > 0.00001 ? p * (hz / r) : vec2(0.0);
  return vec3(h.x, y, h.y);
}

#ifdef STAGE_FRAGMENT
uniform sampler2D colortex12;

vec3 skymap_bilinear(vec2 uv) {
  ivec2 hs = textureSize(colortex12, 0);
  ivec2 hi = hs - 1;
  vec2 pf = uv * vec2(hs) - 0.5;
  ivec2 b0 = ivec2(floor(pf));
  vec2 f = pf - vec2(b0);
  vec3 a = texelFetch(colortex12, clamp(b0, ivec2(0), hi), 0).rgb;
  vec3 b = texelFetch(colortex12, clamp(b0 + ivec2(1, 0), ivec2(0), hi), 0).rgb;
  vec3 c = texelFetch(colortex12, clamp(b0 + ivec2(0, 1), ivec2(0), hi), 0).rgb;
  vec3 d = texelFetch(colortex12, clamp(b0 + ivec2(1, 1), ivec2(0), hi), 0).rgb;
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Radiance along the world direction d (y is made non negative), blurred by the roughness with three bilinear taps.
// The luma shoulder keeps a hot sun texel from spreading into a white blob on the water.
vec3 skymap_sample(vec3 d, float rough) {
  vec2 uv = skymap_uv(d);
  vec2 o = vec2(1.0, 0.6) * (rough * 0.08);
  vec3 c = skymap_bilinear(uv) * 0.5 + skymap_bilinear(uv + o) * 0.25 + skymap_bilinear(uv - o) * 0.25;
  return c / (1.0 + max(luma(c) - 3.0, 0.0) / 3.0);
}
#endif

#endif

#endif

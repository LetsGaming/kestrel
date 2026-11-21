#ifndef INCLUDE_SKYMAP
#define INCLUDE_SKYMAP 1

#include "/include/math.glsl"

// Sky direction map for the water reflection: sky, haze, sun, moon and clouds for every direction of the upper
// hemisphere, in world space, written once per frame into colortex12 by the pass deferred4 (program/deferred_skymap.glsl).
// Layout: a disc in the texture. Radius r = 1 - y^SKYMAP_Q, with y the world up component of the direction, so the zenith
// is the center and the horizon is the rim; the angle is the azimuth of the direction (world x and z). The exponent packs
// more texels near the horizon, where the cloud detail is small and where water reflects most. Texels outside the disc
// hold the horizon color.

// Shared by the water shading and the screen space reflection: the reflected direction with a smooth fold at the horizon
// (a reflection that points into the water is mirrored up) and the surface roughness from the wave normal.
vec3 water_reflect_dir(vec3 dir, vec3 n) {
  vec3 r = reflect(dir, n);
  r.y = sqrt(r.y * r.y + 0.0009);
  return normalize(r);
}

float water_rough(vec3 n, float rough_floor) {
  return clamp(0.06 + 1.2 * length(n.xz) / max(n.y, 0.2) + 0.26 * rainStrength, rough_floor, 0.5);
}

// Wave strength by distance: 1 up to 40 blocks, 0 from 110 blocks. It ends before any chunk border, so the chunk water
// has a flat normal where the LOD water (flat) can start.
float water_far_k(float dist) {
  return far_fade(dist, 40.0, 110.0);
}

// Weight of the LOD water model (constant body depth, no shore, no clouds in the reflection): 0 up to 70 blocks, 1 from 170 (60 and 150 with WATER_SEAM_FIX or WATER_HANDOVER_SOFT).
float water_lod_k(float dist) {
#if WATER_HANDOVER_FIX >= 2
  return 1.0 - far_fade(dist, 40.0, 110.0);
#elif WATER_SEAM_FIX || WATER_HANDOVER_SOFT
  return 1.0 - far_fade(dist, 60.0, 150.0);
#else
  return 1.0 - far_fade(dist, 70.0, 170.0);
#endif
}

// Size of one pixel on the water in blocks, from the distance and the world view direction y.
float water_footprint(float dist, float dir_y) {
  return dist * (1.6 / viewHeight) / max(abs(dir_y), 0.06);
}

// Pixel size on the water used by the wave and swell fades. The footprint above stops growing at a view slope of 0.06 (3.4 degrees):
// a walking eye (1.62 blocks up) sees water beyond 27 blocks under that slope, where a pixel really spans 10 times more, so the
// waves and the swell stay on while they alias. WATER_GRAZING_FIX 1 clamps at 0.02, 2 at 0.006.
float water_footprint_aa(float dist, float dir_y) {
#if WATER_GRAZING_FIX >= 2
  return dist * (1.6 / viewHeight) / max(abs(dir_y), 0.006);
#elif WATER_GRAZING_FIX == 1
  return dist * (1.6 / viewHeight) / max(abs(dir_y), 0.02);
#else
  return water_footprint(dist, dir_y);
#endif
}

// 0 while the waves are resolved, 1 once a pixel spans most of a mid wave. Feeds the glint roughness floor.
float water_detail_loss(float fp) {
  return smoothstep(0.7, 2.0, fp);
}

// Glint roughness floor of the chunk water: the LOD value (0.2) once the waves have faded, lower while they show.
float water_rough_floor(float dist, float dir_y) {
  return 0.2 * max(1.0 - water_far_k(dist), water_detail_loss(water_footprint_aa(dist, dir_y)));
}

// Identity up to half of m, then an exponential shoulder that approaches m without a hard edge.
float water_soft_cap(float x, float m) {
  float knee = 0.5 * m;
  return min(x, knee) + knee * (1.0 - exp(-max(x - knee, 0.0) / knee));
}

vec3 water_soft_luma(vec3 c, float m) {
  float l = max(luma(c), 0.0001);
  return c * (water_soft_cap(l, m) / l);
}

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

vec4 skymap_bilinear4(vec2 uv) {
  ivec2 hs = textureSize(colortex12, 0);
  ivec2 hi = hs - 1;
  vec2 pf = uv * vec2(hs) - 0.5;
  ivec2 b0 = ivec2(floor(pf));
  vec2 f = pf - vec2(b0);
  vec4 a = texelFetch(colortex12, clamp(b0, ivec2(0), hi), 0);
  vec4 b = texelFetch(colortex12, clamp(b0 + ivec2(1, 0), ivec2(0), hi), 0);
  vec4 c = texelFetch(colortex12, clamp(b0 + ivec2(0, 1), ivec2(0), hi), 0);
  vec4 d = texelFetch(colortex12, clamp(b0 + ivec2(1, 1), ivec2(0), hi), 0);
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Cubic B-spline filter of the map in four bilinear taps. It has no kinks and no blocks where a texel spans many pixels
// (the window under water magnifies the zenith texels by about 90).
vec4 skymap_bspline(vec3 d) {
  vec2 hs = vec2(textureSize(colortex12, 0));
  vec2 p = skymap_uv(d) * hs - 0.5;
  vec2 i = floor(p);
  vec2 f = p - i;
  vec2 f2 = f * f;
  vec2 f3 = f2 * f;
  vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
  vec2 w1 = (3.0 * f3 - 6.0 * f2 + 4.0) / 6.0;
  vec2 w2 = (-3.0 * f3 + 3.0 * f2 + 3.0 * f + 1.0) / 6.0;
  vec2 w3 = f3 / 6.0;
  vec2 g0 = w0 + w1;
  vec2 g1 = w2 + w3;
  vec2 h0 = (i - 1.0 + w1 / g0 + 0.5) / hs;
  vec2 h1 = (i + 1.0 + w3 / g1 + 0.5) / hs;
  return g0.y * (g0.x * skymap_bilinear4(vec2(h0.x, h0.y)) + g1.x * skymap_bilinear4(vec2(h1.x, h0.y)))
       + g1.y * (g0.x * skymap_bilinear4(vec2(h0.x, h1.y)) + g1.x * skymap_bilinear4(vec2(h1.x, h1.y)));
}

// Radiance along the world direction d (y is made non negative), blurred by the roughness with three bilinear taps (two at REFLECTIONS 1).
// The taps run along the elevation (radial in the disc): ripples smear a reflection mostly in elevation, so that blur
// hides the vertical streaks without softening the azimuth detail. The luma shoulder keeps a hot sun texel from
// spreading into a white blob on the water.
vec3 skymap_sample(vec3 d, float rough) {
  vec2 uv = skymap_uv(d);
  vec2 rp = uv * 2.0 - 1.0;
  vec2 o = (dot(rp, rp) > 0.0001 ? normalize(rp) : vec2(1.0, 0.0)) * (rough * 0.1);
#if REFLECTIONS >= 2
  vec3 c = skymap_bilinear(uv) * 0.5 + skymap_bilinear(uv + o) * 0.25 + skymap_bilinear(uv - o) * 0.25;
#else
  // Standard: two taps at plus and minus 0.7 of the offset, 8 texel fetches instead of 12.
  vec3 c = (skymap_bilinear(uv + o * 0.7) + skymap_bilinear(uv - o * 0.7)) * 0.5;
#endif
  return c / (1.0 + max(luma(c) - 3.0, 0.0) / 3.0);
}
#endif

#endif

#endif

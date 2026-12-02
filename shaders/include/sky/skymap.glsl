#ifndef INCLUDE_SKYMAP
#define INCLUDE_SKYMAP 1

#include "/include/math.glsl"

// Sky direction map for the water reflection: sky, haze, sun, moon and clouds for every direction of the upper
// hemisphere, in world space, written once per frame into colortex12 by the pass deferred4 (program/deferred_skymap.glsl).
// Layout: a disc in the texture. Radius r = 1 - y^SKYMAP_Q, with y the world up component of the direction, so the zenith
// is the center and the horizon is the rim; the angle is the azimuth of the direction (world x and z). The exponent packs
// more texels near the horizon, where the cloud detail is small and where water reflects most. Texels outside the disc
// hold the horizon color.
// Channels: rgb radiance, a 1 valid, 0 written under water (stale). Writer: deferred4. Readers: deferred4 (history) and
// the water reflection (skymap_sample).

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

// Wave strength by distance: 1 up to 40 blocks, 0 from 110 blocks, or sooner at a render distance under 9 chunks, where the
// range follows far. It ends before any chunk border, so the chunk water has a flat normal where the LOD water (flat) can start.
float water_far_k(float dist) {
  return far_fade(dist, min(40.0, 0.35 * far), min(110.0, 0.8 * far));
}

// Weight of the LOD water model (constant body depth, no shore, no clouds in the reflection): 0 up to 60 blocks, 1 from 150.
float water_lod_k(float dist) {
  return 1.0 - far_fade(dist, 60.0, 150.0);
}

// Size of one pixel on the water in blocks, from the distance and the world view direction y.
float water_footprint(float dist, float dir_y) {
  return dist * (1.6 / viewHeight) / max(abs(dir_y), 0.06);
}

// 0 while the waves are resolved, 1 once a pixel spans most of a mid wave. Feeds the glint roughness floor.
float water_detail_loss(float fp) {
  return smoothstep(0.7, 2.0, fp);
}

// Roughness of the glint of far chunk water once the waves have faded. The Voxy water and the reflection of chunk water share it.
#define LOD_WATER_ROUGHNESS 0.2

// Glint roughness floor of the chunk water: the LOD value once the waves have faded, lower while they show.
float water_rough_floor(float dist, float dir_y) {
  return LOD_WATER_ROUGHNESS * max(1.0 - water_far_k(dist), water_detail_loss(water_footprint(dist, dir_y)));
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

// skymap_sample offsets its taps along the radius by rough * SKYMAP_BLUR_SCALE in uv, rough is at most SKYMAP_MAX_ROUGH (the clamp of
// water_rough). Texels farther from the center than skymap_reach have no reader, the pass leaves them alone.
const float SKYMAP_BLUR_SCALE = 0.1;
const float SKYMAP_MAX_ROUGH = 0.5;

// Radius in disc units (1 is the rim) up to which a texel can be read: the rim, twice the largest tap offset (uv to disc units) and
// two texels of the bilinear footprint.
float skymap_reach(vec2 size) {
  return 1.0 + 2.0 * SKYMAP_MAX_ROUGH * SKYMAP_BLUR_SCALE + 4.0 / min(size.x, size.y);
}

#if SKYMAP_DEV_BACK > 0
// A water reflection reads the map near the view azimuth, and near the zenith in a steep view. The other texels are
// updated less often. The shift slows their cloud jitter by the same factor, so its step per update does not change.
const int SKYMAP_BEHIND_PERIOD = 16;
const int SKYMAP_BEHIND_JITTER_SHIFT = 2;
const float SKYMAP_BEHIND_COS = -0.173648;
const float SKYMAP_CAP_R = 0.3;

// disc is the texel position in disc units, fwd the horizontal part of the view direction (world x and z). A view within
// 6 degrees of straight up or down has no azimuth.
bool skymap_behind(vec2 disc, vec2 fwd) {
  float r = length(disc);
  float f = length(fwd);
  return r > SKYMAP_CAP_R && f > 0.1 && dot(disc, fwd) < SKYMAP_BEHIND_COS * r * f;
}
#endif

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
  return textureLod(colortex12, uv, 0.0).rgb;
}

// Radiance along the world direction d (y is made non negative), blurred by the roughness with three bilinear taps (two at REFLECTIONS 1).
// The taps run along the elevation (radial in the disc): ripples smear a reflection mostly in elevation, so that blur
// hides the vertical streaks without softening the azimuth detail. The luma shoulder keeps a hot sun texel from
// spreading into a white blob on the water.
vec3 skymap_sample(vec3 d, float rough) {
  vec2 uv = skymap_uv(d);
  vec2 rp = uv * 2.0 - 1.0;
  vec2 o = (dot(rp, rp) > 0.0001 ? normalize(rp) : vec2(1.0, 0.0)) * (rough * SKYMAP_BLUR_SCALE);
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

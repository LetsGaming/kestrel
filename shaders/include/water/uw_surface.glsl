#ifndef INCLUDE_UW_SURFACE
#define INCLUDE_UW_SURFACE 1

// The wave slope and normal of the surface seen from below. Include after settings.glsl and uniforms.glsl.

#include "/include/math.glsl"
#include "/include/sky/skymap.glsl"
#ifndef LOD_PATH
#include "/include/water/slope.glsl"
#endif

// Surface slope at the world position wxz that a view ray hits after path blocks: the three long octaves of the water wave
// field, scaled by UNDERWATER_RIPPLE. The LOD water layer is flat.
vec2 uw_slope(vec2 wxz, float path, float dir_y) {
  vec2 sl = vec2(0.0);
#ifndef LOD_PATH
  if (UW_RIPPLE_EFF > 0.0) {
    float fp = water_footprint(path, dir_y);
    sl = water_slope_range(wxz, frameTimeCounter, fp, path, 0, 3) * UW_RIPPLE_EFF;
    sl /= max(1.0, length(sl) / 0.25);
  }
#endif
  return sl;
}

// Upward surface normal at the point a view ray dir hits after path blocks.
vec3 uw_normal(vec3 dir, float path) {
  vec2 sl = uw_slope(cameraPosition.xz + dir.xz * path, path, dir.y);
  return normalize(vec3(-sl.x, 1.0, -sl.y));
}

#if UW_COMBINED
// Window 7 evaluates its wave fields at the world position times this, so its waves are that much shorter.
const float UW_COMB_WAVE_SCALE = 2.6;

// The slope of window 7 in two parts at the hit point of the view ray: the long waves (octaves 0 to 2, the same field and clamp
// as uw_slope) tilt the normal of the cone edge, the short waves (octaves 3 to 6, wavelengths 3.5 to 1.2
// blocks) only bend and shade the sky. Both come from the world position of the hit, so the pattern shrinks toward the horizon
// by perspective with no extra work. wxz is scaled by UW_COMB_WAVE_SCALE, and the pixel footprint is scaled to match.
void uw_slope_split(vec2 wxz, float path, float dir_y, out vec2 sl_long, out vec2 sl_short) {
  sl_long = vec2(0.0);
  sl_short = vec2(0.0);
#ifndef LOD_PATH
  if (UW_RIPPLE_EFF > 0.0) {
    float fp = water_footprint(path, dir_y) * UW_COMB_WAVE_SCALE;
    sl_long = water_slope_range(wxz, frameTimeCounter, fp, path, 0, 3) * UW_RIPPLE_EFF;
    sl_long /= max(1.0, length(sl_long) / 0.25);
    sl_short = water_slope_range(wxz, frameTimeCounter, fp, path, 3, 7) * UW_RIPPLE_EFF;
  }
#endif
}
#endif

#endif

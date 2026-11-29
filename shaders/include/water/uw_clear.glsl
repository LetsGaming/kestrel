#ifndef INCLUDE_UW_CLEAR
#define INCLUDE_UW_CLEAR 1

// uw_clear_apply: the sky through a transparent surface (UNDERWATER_WINDOW 6). Include after settings.glsl and uniforms.glsl.

#include "/include/water/optics.glsl"
#include "/include/water/uw_optics.glsl"

#ifdef PASS_SCREEN
#if UW_CLEAR
// UNDERWATER_WINDOW 6 (clear): no window, no mirror, no rim. The surface is transparent from below. The sky pixel that the deferred
// pass drew (sky, sun and the full detail clouds, as above water) is seen straight along the view direction. The water only absorbs
// along the path to the surface (long for flat rays) and adds its veil, so the view fades into the water colour toward the horizon.
// A few pixels of ripple offset (composite) give the surface its movement.
const float UW_CLEAR_RIPPLE_PX = 14.0;
vec3 uw_clear_apply(vec3 sky, float path) {
  float p = clamp(path, 0.25, 60.0);
  vec3 trans = exp(-uw_extinction() * p);
  float veil = 1.0 - exp(-uw_extinction().g * p * 0.5);
  vec3 col = sky * trans + uw_scatter() * (0.6 * veil);
#if UW_CALM
  return uw_calm_cap(col);
#else
  return col;
#endif
}
#endif
#endif

#endif

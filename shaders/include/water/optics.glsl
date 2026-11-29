#ifndef INCLUDE_WATER_OPTICS
#define INCLUDE_WATER_OPTICS 1

// Water absorption and scatter, and the shared wave slope amplitude. Include after settings.glsl and uniforms.glsl.

#include "/include/sky/sky.glsl"
#include "/include/math.glsl"

// The one water absorption model (Beer-Lambert): extinction per block and channel, red dies first. Used by the water
// surface shading, the scene seen through the water (composite_blend) and the fog and sky seen from below.
vec3 water_extinction() {
  return vec3(0.30, 0.09, 0.05) * WATER_CLARITY;
}

// Water seen from above absorbs more than the underwater view, which keeps water_extinction(): a darker, bluer body, most
// visible under a low warm sun.
vec3 water_surface_extinction() {
  return water_extinction() * 1.7;
}

// Camera under water only. The surface seen from above keeps water_extinction().
#if UNDERWATER_VIS == 1
#define UW_EXT_SCALE 0.5
#define UW_EXT_FIXED 0.5
#define UW_NIGHT_FLOOR 0.22
#define UW_NIGHT_SPAN 0.78
#elif UNDERWATER_VIS == 2
#define UW_EXT_SCALE 0.33
#define UW_EXT_FIXED 0.0
#define UW_NIGHT_FLOOR 0.22
#define UW_NIGHT_SPAN 0.78
#else
#define UW_EXT_SCALE 1.0
#define UW_EXT_FIXED 2.0
#define UW_NIGHT_FLOOR 0.15
#define UW_NIGHT_SPAN 0.85
#endif

// The surface from below and the fog read this one function.
vec3 uw_extinction() {
#if UNDERWATER_VIS == 0
  return water_extinction();
#else
  return water_extinction() * UW_EXT_SCALE;
#endif
}

vec3 water_transmittance(float path) {
  return exp(-water_surface_extinction() * path);
}

// Single channel stand in for a transmittance, the weight the alpha blend of the water layer applies to the scene.
float water_trans_scalar(vec3 t) {
  return dot(t, vec3(0.2, 0.45, 0.35));
}

// Typical wave slope of the lowest octave at WATER_WAVE_STRENGTH 1. The wave octaves start from it and the refraction
// offset caps the slope at three times it, so normals and refraction share one amplitude.
#define WATER_SLOPE_BASE 0.11

// Blue-green light that water scatters into the view.
vec3 uw_scatter() {
  return vec3(0.015, 0.085, 0.115) * (UW_NIGHT_FLOOR + UW_NIGHT_SPAN * day_factor());
}

#endif

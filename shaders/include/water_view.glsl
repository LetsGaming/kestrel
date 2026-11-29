#ifndef INCLUDE_WATER_VIEW
#define INCLUDE_WATER_VIEW 1

// What the camera sees under water and through water: the sky above a swimmer and the refracted scene behind a
// water surface. Include after settings.glsl and uniforms.glsl.

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/sky/sky.glsl"
#include "/include/sky/fog.glsl"
#include "/include/sky/skymap.glsl"
#ifndef LOD_PATH
#include "/include/water/slope.glsl"
#endif

#include "/include/water/uw_optics.glsl"
#include "/include/water/uw_surface.glsl"
#include "/include/water/uw_clear.glsl"
#include "/include/water/uw_combined.glsl"
#include "/include/water/refract.glsl"

#endif

#ifndef INCLUDE_CLOUDS
#define INCLUDE_CLOUDS 1

// The cloud layers and their shadows: the public interface over sky/clouds/. Include after settings.glsl and
// uniforms.glsl.

#define CS_SUN_A 0.04
#define CS_SUN_B 0.18

#include "/include/sky/fog.glsl"
#include "/include/sky/cloud_wind.glsl"

#if DIMENSION == 0 && CLOUDS_AMOUNT > 0 && !defined(LOD_PATH)
#define CLOUDS_ACTIVE 1
#if CLOUD_WEATHER_BAKE == 1
#define CLOUD_BAKE_READ 1
#endif
#if CLOUD_SHADOWS > 0
#define CS_MAP_ON 1
#endif
#if CLOUD_QUALITY > 0
#define CLOUD_BUFFERED 1
#if CLOUD_QUALITY >= 3
#define CLOUD_BUF_DIV 2.5
#elif CLOUD_QUALITY == 2
#define CLOUD_BUF_DIV 3.0
#else
#define CLOUD_BUF_DIV 4.0
#endif
#endif
#endif

#ifdef CLOUDS_ACTIVE
#include "/include/sky/clouds/config.glsl"
#include "/include/sky/clouds/weather.glsl"
#include "/include/sky/clouds/density.glsl"
#include "/include/sky/clouds/shadow.glsl"
#include "/include/sky/clouds/light.glsl"
#include "/include/sky/clouds/march.glsl"
#include "/include/sky/clouds/thin.glsl"
#endif

#if !defined(CLOUDS_ACTIVE) || CLOUD_SHADOWS == 0
float cloud_shadow_at(vec3 rel, float max_s) {
  return 1.0;
}

float cloud_shadow_opacity(vec3 rel) {
  return 0.0;
}

float cloud_ground_shadow(vec3 rel) {
  return 1.0;
}
#endif

#endif

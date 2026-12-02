#ifndef INCLUDE_FOLIAGE_WIND
#define INCLUDE_FOLIAGE_WIND 1

#include "/include/sky/cloud_wind.glsl"
#include "/include/block_ids.glsl"

#ifndef FW_TIME_DECLARED
#define FW_TIME_DECLARED 1
uniform float frameTimeCounter;
#endif

#define FW_ID_MIN BLOCK_ID_LEAVES
#define FW_ID_MAX BLOCK_ID_LILY_PAD
#define FW_FADE_START 80.0
#define FW_FADE_END 128.0

// frameTimeCounter wraps at 3600 s. A whole number of cycles per 3600 s keeps the wave continuous at the wrap.
float fw_w(float hz) {
  return 6.2831853 * floor(hz * float(FOLIAGE_WAVE_SPEED) * 3600.0 + 0.5) / 3600.0;
}

// The clouds move against CLOUD_WIND_VEC, so the air flows toward the negative direction.
const vec2 FW_DIR = -CLOUD_WIND_DIR;
const vec2 FW_PERP = vec2(-FW_DIR.y, FW_DIR.x);

float fw_gust(vec2 xz, float t) {
  float bend = sin(dot(xz, FW_PERP) * 0.07 + t * fw_w(0.05)) * 1.7;
  float g = sin(dot(xz, FW_DIR) * 0.13 - t * fw_w(0.18) + bend);
  return 0.35 + 0.65 * (0.5 + 0.5 * g);
}

// rel is the camera relative vertex position, n the model space normal, top is 1.0 on the upper vertices of a sprite.
// Only rain and thunder scale the amplitude. They never scale the frequency, so the phase cannot jump when the weather changes.
vec3 foliage_wind(vec3 rel, float id_f, float top, vec3 n) {
  int id = int(id_f + 0.5);
  if (id < FW_ID_MIN || id > FW_ID_MAX) {
    return vec3(0.0);
  }
  float fade = 1.0 - smoothstep(FW_FADE_START, FW_FADE_END, length(rel));
  float amp = (FOLIAGE_WAVING >= 2 ? 1.7 : 1.0) * (1.0 + 0.8 * rainStrength + 0.8 * thunderStrength) * fade;
  if (amp <= 0.0) {
    return vec3(0.0);
  }
  vec3 wp = rel + cameraPosition;
  float t = frameTimeCounter;
  // The ids are the wind classes of block.properties.
  if (id == BLOCK_ID_LILY_PAD) {
    return vec3(0.0, 0.015 * amp * sin(fw_w(0.5) * t + dot(wp.xz, vec2(0.9, 0.5))), 0.0);
  }
  float a = 0.0;
  float hz = 0.7;
  float flut = 0.0;
  float w = top;
  float y_phase = 0.0;
  bool slide = false;
  bool sink = true;
  if (id == BLOCK_ID_LEAVES) {
    a = 0.03; hz = 0.55; flut = 0.3; w = 1.0; sink = false;
  } else if (id == BLOCK_ID_GROUND_PLANT) {
    a = 0.12; hz = 0.75; flut = 0.25;
  } else if (id == BLOCK_ID_FLOWER) {
    a = 0.08; hz = 0.65; flut = 0.2;
  } else if (id == BLOCK_ID_CROP) {
    a = 0.07; hz = 0.7; flut = 0.2;
  } else if (id == BLOCK_ID_TALL_PLANT_LOWER) {
    a = 0.22; hz = 0.45; flut = 0.2; w = pow(0.5 * top, 1.5);
  } else if (id == BLOCK_ID_TALL_PLANT_UPPER) {
    a = 0.22; hz = 0.45; flut = 0.2; w = pow(0.5 + 0.5 * top, 1.5);
  } else if (id == BLOCK_ID_CLIMBING_PLANT) {
    a = 0.04; hz = 0.65; w = 1.0; y_phase = 0.5; slide = true; sink = false;
  } else if (id == BLOCK_ID_SEAGRASS) {
    a = 0.1; hz = 0.42;
  } else if (id == BLOCK_ID_TALL_SEAGRASS_LOWER) {
    a = 0.14; hz = 0.38; w = pow(0.5 * top, 1.5);
  } else if (id == BLOCK_ID_TALL_SEAGRASS_UPPER) {
    a = 0.14; hz = 0.38; w = pow(0.5 + 0.5 * top, 1.5);
  } else {
    a = 0.12; hz = 0.32; w = 1.0; y_phase = 0.6; sink = false;
  }
  // The phase is continuous in world position. A per block phase would tear sprites and crack leaf cubes.
  float ph = dot(wp.xz, vec2(0.37, 0.29)) + y_phase * wp.y;
  float main_s = sin(fw_w(hz) * t + ph);
  float flut_s = sin(fw_w(hz * 3.1) * t + ph * 2.3);
  float m = (mix(main_s, flut_s, flut) * 0.5 + 0.5) * fw_gust(wp.xz, t);
  float k = a * w * amp;
  vec3 d = vec3(0.0);
  d.xz = FW_DIR * ((m - 0.35) * k) + FW_PERP * (flut_s * 0.3 * k);
  if (sink) {
    d.y = -0.5 * dot(d.xz, d.xz);
  }
  if (slide) {
    d -= n * dot(d, n);
  }
  return d;
}

#endif

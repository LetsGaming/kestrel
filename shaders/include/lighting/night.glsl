#ifndef INCLUDE_NIGHT
#define INCLUDE_NIGHT 1

#include "/include/sky/sky.glsl"

const float NIGHT_FLOOR_LUMA = 0.045;
const float NIGHT_DESAT = 0.22;
const vec3 NIGHT_TINT = vec3(0.775, 1.025, 1.40);
// Lowest share of the night floor that reaches a surface without sky light.
const float NIGHT_CAVE_GATE = 0.3;

#if NIGHT_MOON_LIGHT == 0
#define NIGHT_MOON_STRENGTH 0.12
#elif NIGHT_MOON_LIGHT == 2
#define NIGHT_MOON_STRENGTH 0.26
#else
#define NIGHT_MOON_STRENGTH 0.18
#endif

vec3 night_moon_light() {
  return vec3(0.28, 0.38, 0.60) * (NIGHT_MOON_STRENGTH * NIGHT_BRIGHTNESS * moon_phase_scale());
}

// Lifts dark ambient to a cool blue floor so open terrain stays readable away from lights. The floor shrinks
// under roofs and in caves through the sky light gate.
vec3 night_ambient(vec3 amb, float sky_lm) {
#if DIMENSION == 0
  float night = sky_night_amount();
  if (night <= 0.0) {
    return amb;
  }
  float gate = mix(NIGHT_CAVE_GATE, 1.0, sky_lm * sky_lm);
  float fl = NIGHT_FLOOR_LUMA * NIGHT_BRIGHTNESS * moon_phase_scale() * night * gate;
  float l = luma(amb);
  vec3 a = amb * clamp(fl / max(l, 0.0001), 1.0, 4.0);
  a += NIGHT_TINT * max(fl - luma(a), 0.0);
  float la = luma(a);
  float desat = NIGHT_DESAT * night * (1.0 - smoothstep(fl, fl * 3.0, la));
  return mix(a, vec3(la), desat);
#else
  return amb;
#endif
}

#endif

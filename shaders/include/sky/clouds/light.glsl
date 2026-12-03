#ifndef INCLUDE_CLOUDS_LIGHT
#define INCLUDE_CLOUDS_LIGHT 1

// Ray jitter, light colours and the final grading of a cloud sample, shared by all tiers.

#include "/include/math.glsl"
#include "/include/sky/sky.glsl"
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds/config.glsl"
#include "/include/sky/clouds/weather.glsl"

float cloud_ign() {
#ifdef CLOUD_JITTER_TEXEL
  float bn = texelFetch(noisetex, CLOUD_JITTER_TEXEL & ivec2(255), 0).r;
  return fract(bn + 0.61803399 * float(CLOUD_JITTER_FRAME % 1024));
#elif defined(STAGE_FRAGMENT)
#ifdef CLOUD_JITTER_FRAME
  float bn = texelFetch(noisetex, ivec2(gl_FragCoord.xy) & ivec2(255), 0).r;
  return fract(bn + 0.61803399 * float(CLOUD_JITTER_FRAME % 1024));
#else
  return fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
#endif
#else
  return 0.5;
#endif
}

// Weight of the golden hour look: 1 for a sun on the horizon, 0 from a sun height of 25 degrees up, and 0 at night.
// Rain removes it, so a dusk deck stays grey.
// dw is the day weight from cloud_light: 1 by day, 0 at night.
float cloud_golden(float sun_y, float dw, float rain) {
  return (1.0 - smoothstep(0.15, 0.42, sun_y)) * (1.0 - rain) * dw;
}

vec3 cloud_moon_color() {
  return vec3(0.55, 0.68, 1.0) * 0.05 * CLOUD_MOON_GAIN * moon_phase_scale() * NIGHT_BRIGHTNESS;
}

// Color of the sun after its path through a clean atmosphere: the blue loses most at a long path, so the light turns
// yellow, orange and red as the sun sinks. Largest channel is 1. CLOUD_SUN_TINT is the exponent, 0 gives white.
// The golden weight raises the exponent so the low sun keeps its saturation.
vec3 cloud_sun_tint(float mu, float golden) {
  float m0 = max(mu, 0.02);
  float m = 1.0 / (m0 + 0.50572 * pow(degrees(asin(min(m0, 1.0))) + 6.07995, -1.6364));
  vec3 t = exp(-vec3(0.10, 0.17, 0.32) * m);
  return pow(t / t.r, vec3(CLOUD_SUN_TINT * (1.0 + 0.8 * golden)));
}

// Light colors shared by all tiers. Returns the day weight dw (1 by day, 0 at night) and the dominant light direction in ld
// with its color in sun_c. SUNSET_WARMTH adds a golden pull for a low sun on top of the physical tint.
// The twilight blend fades the sun out and the moon in over sun heights -0.10 to 0.14. The light of the weaker body is
// added to the color. The direction is the one of the stronger body, each weighted by how far it is above the horizon,
// so it cannot swap to the moon while the sun is still up.
float cloud_light(out vec3 ld, out vec3 sun_c) {
  vec3 s = sun_dir_world();
  float dw = smoothstep(-0.10, 0.14, s.y);
  vec3 day_c = vec3(0.0);
  if (dw > 0.0) {
    day_c = cloud_sun_tint(s.y, cloud_golden(s.y, 1.0, cloud_state().rain)) * (2.0 * CLOUD_SUN_STRENGTH * mix(0.55, 1.0, smoothstep(0.0, 0.3, s.y)));
    float warm = SUNSET_WARMTH * smoothstep(-0.10, 0.14, s.y) * (1.0 - smoothstep(0.12, 0.4, s.y));
    day_c *= mix(vec3(1.0), vec3(1.0, 0.74, 0.48), saturate(0.45 * warm));
    day_c *= 1.0 - 0.22 * lowsun_k();
  }
  vec3 eff_day = day_c * dw;
  vec3 eff_moon = cloud_moon_color() * (1.0 - dw);
  float seen_day = luma(eff_day) * smoothstep(-0.08, 0.02, s.y);
  float seen_moon = luma(eff_moon) * smoothstep(-0.02, 0.08, -s.y);
  ld = seen_day > seen_moon ? s : -s;
  sun_c = eff_day + eff_moon;
  return dw;
}

// Night sky luma without the twilight glow and the zenith hue of the night sky. twk is 1 for a sun height below -0.06 and 0
// from 0.02 up, so day is untouched. The glow only adds to the sky luma, so the reference is the smaller of the two.
float cloud_night_ref(vec3 dir, vec3 sky, vec3 sky_up, out vec3 hue, out float twk) {
  twk = (1.0 - smoothstep(-0.06, 0.02, sun_dir_world().y)) * CN_TWILIGHT;
  float lu = max(luma(sky_up), 0.0001);
  hue = sky_up / lu;
  float lnight = lu * mix(1.0, 2.6, exp(-3.4 * clamp(dir.y, 0.0, 1.0)));
  return mix(luma(sky), min(luma(sky), 1.5 * lnight), twk);
}

// Final grading shared by all tiers: haze for distant clouds, the night luma cap, rain desaturation.
vec3 cloud_finish(vec3 rgb, float dist, vec3 dir, vec3 sky, float dw, float lit_cap) {
  vec3 lin;
  vec3 fc = fog_color_at(dir);
  float lref = luma(sky);
  if (dw < 1.0) {
    vec3 nhue;
    float twk;
    lref = cloud_night_ref(dir, sky, sky_radiance(vec3(0.0, 1.0, 0.0)), nhue, twk);
    float lf = luma(fc);
    fc = mix(fc, nhue * min(lf, 1.5 * lref), twk);
  }
  vec3 t = fog_scatter(dist, dir, fc, lin);
  rgb = rgb * t + lin;
  if (dw < 1.0) {
    // Soft knee instead of a hard min: a hard cap makes thick cloud a flat plateau with a step at its edge.
    CloudState cs = cloud_state();
    float nk_lit = lit_cap * (1.0 - smoothstep(0.0, 0.45, cs.day)) * (1.0 - cs.rain);
    float cap = mix(CLOUD_NIGHT_CAP, mix(CLOUD_NIGHT_CAP_LIT, CN_CAP_LIT, saturate(1.0 - smoothstep(0.0, 0.45, cs.day))), nk_lit) * lref + 0.004;
    rgb *= mix(1.0, pow(1.0 + pow(luma(rgb) / cap, 3.0), -1.0 / 3.0), 1.0 - dw);
  }
  CloudState cst = cloud_state();
#if RAIN_SKY_TINT > 0
  float lag = rainStrength * (1.0 - cst.rain);
  float tk = lag * (0.3 + 0.7 * cst.day) * (RAIN_SKY_TINT == 2 ? 0.75 : 0.5);
  rgb = mix(rgb, vec3(luma(rgb)) * RAIN_GREY_TINT * 0.6, tk);
#endif
  return mix(rgb, vec3(luma(rgb) * 0.8), cst.rain * 0.5);
}

#endif

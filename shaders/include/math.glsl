#ifndef INCLUDE_MATH
#define INCLUDE_MATH 1

float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, vec3(0.0), vec3(1.0)); }
float sq(float x) { return x * x; }
// 1 below a, 0 above b, smooth in between. Every distance effect ends through this with its own a and b.
float far_fade(float d, float a, float b) {
  float t = clamp((d - a) / (b - a), 0.0, 1.0);
  return 1.0 - t * t * (3.0 - 2.0 * t);
}
// World height of the Overworld sea. The haze densities are constant below it.
#define SEA_LEVEL 62.0
// Height of the water surface of the Overworld sea: the block top at 63 minus the 0.11 drop of the water surface.
#define SEA_SURFACE_Y 62.89
// Sine of the sun elevation where the day ramp starts and where it is complete. Exposure, tonemap, sky and clouds share it.
#define DAY_RAMP_LO -0.12
#define DAY_RAMP_HI 0.2
const float WRAP_PERIOD = 3600.0;
// A field that is not periodic over WRAP_PERIOD blends two time bases after the wrap, in a loop over i 0 to 1 so that the
// field is compiled once. i 0 is the old base with weight 1 - k, i 1 the new one with weight k.
float wrap_time(float t, int i) { return i == 0 ? t + WRAP_PERIOD : t; }
float wrap_weight(float k, int i) { return i == 0 ? 1.0 - k : k; }
// frameTimeCounter wraps at WRAP_PERIOD. A time rate in rad/s rounded to a whole number of cycles per 3600 s keeps a sine of
// time continuous at the wrap. The rounding moves a rate by at most 0.5 cycle per 3600 s, 0.00087 rad/s.
float wrap_rate(float r) { return 6.2831853 * floor(r * (WRAP_PERIOD / 6.2831853) + 0.5) / WRAP_PERIOD; }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// Zero length input returns fallback instead of NaN.
vec3 safe_normalize(vec3 v, vec3 fallback) {
  float l2 = dot(v, v);
  return l2 > 1e-8 ? v * inversesqrt(l2) : fallback;
}

// Last step before an HDR render target write: NaN and Inf become 0, the rest is capped below the R11F and half range.
vec3 hdr_safe(vec3 c) {
  return (any(isnan(c)) || any(isinf(c))) ? vec3(0.0) : clamp(c, vec3(0.0), vec3(64000.0));
}

#endif

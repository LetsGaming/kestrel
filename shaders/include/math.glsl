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
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// Zero length input returns fallback instead of NaN.
vec3 safe_normalize(vec3 v, vec3 fallback) {
#if COMPAT_NAN_GUARD
  float l2 = dot(v, v);
  return l2 > 1e-8 ? v * inversesqrt(l2) : fallback;
#else
  return normalize(v);
#endif
}

// Last step before an HDR render target write: NaN and Inf become 0, the rest is capped below the R11F and half range.
vec3 hdr_safe(vec3 c) {
#if COMPAT_NAN_GUARD
  return (any(isnan(c)) || any(isinf(c))) ? vec3(0.0) : clamp(c, vec3(0.0), vec3(64000.0));
#else
  return c;
#endif
}

#endif

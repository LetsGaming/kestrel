#ifndef INCLUDE_TONEMAP
#define INCLUDE_TONEMAP 1

#include "/include/math.glsl"

// GRADE_TOE, eased toward a third of its value as night falls so dark terrain keeps its texture.
float grade_toe_amount() {
#if DIMENSION == 0
  float night = 1.0 - smoothstep(-0.12, 0.20, sin(sunAngle * 6.2831853));
  return GRADE_TOE * (1.0 - 0.65 * night);
#else
  return GRADE_TOE;
#endif
}

// Highlight shoulder before the curve: a peak up to HI_KNEE passes unchanged and brighter ones approach HI_LIMIT, below the
// white point, so sunlit snow, quartz and white wool keep their shading. The hue is kept.
#define HI_KNEE 1.6
#define HI_LIMIT 3.7
vec3 tonemap_shoulder(vec3 c) {
#if DIMENSION == 0
  float peak = max(c.r, max(c.g, c.b));
  if (peak > HI_KNEE) {
    float over = peak - HI_KNEE;
    float span = HI_LIMIT - HI_KNEE;
    c *= (HI_KNEE + over * span / (over + span)) / peak;
  }
#endif
  return c;
}

// Extended Reinhard with white point 4, a smoothstep blend for the toe, and highlight desaturation (GRADE_CURVE 0).
vec3 tonemap_film(vec3 c) {
  c = max(c, vec3(0.0));
  float l = luma(c);
  c = tonemap_shoulder(c);
  vec3 y = c * (1.0 + c / 16.0) / (1.0 + c);
  y = min(y, vec3(1.0));
  vec3 s = y * y * (3.0 - 2.0 * y);
  y = mix(y, s, grade_toe_amount());
  float d = smoothstep(1.0, 4.0, l) * GRADE_DESAT;
  return mix(y, vec3(luma(y)), d);
}

// Per channel film curve: 0.18 in gives about 0.20 out, white at 16, per channel highlight desaturation (GRADE_CURVE 1).
vec3 tonemap_curve(vec3 c) {
  vec3 xa = pow(max(c, vec3(0.0)), vec3(1.45));
  return xa / (pow(xa, vec3(0.97)) * 1.121794 + 0.315454);
}

vec3 tonemap_soften(vec3 c) {
  float l = luma(c);
  if (l > 2.0) {
    c *= (2.0 + (l - 2.0) * 0.5) / l;
  }
  return c;
}

vec3 tonemap_film_candidate(vec3 c) {
  c = tonemap_soften(max(c, vec3(0.0)));
  float l = luma(c);
  c = mix(c, vec3(l), smoothstep(1.0, 4.0, l) * GRADE_DESAT);
  vec3 y = tonemap_curve(c);
  float toe = (1.0 - grade_toe_amount()) * (1.0 - smoothstep(0.0, 0.1, l));
  return mix(y, c, toe);
}

vec3 tonemap_apply(vec3 c) {
#if GRADE_CURVE == 1
  return saturate(tonemap_film_candidate(c));
#else
  return tonemap_film(c);
#endif
}

// Soft cap on the chroma of bright, strongly saturated colors (cherry leaves). Works on tonemapped linear color and
// scales chroma around luma, so luma is kept.
vec3 grade_compress(vec3 c) {
  if (GRADE_COMPRESS <= 0.0) {
    return c;
  }
  float l = luma(c);
  float mx = max(c.r, max(c.g, c.b));
  float mn = min(c.r, min(c.g, c.b));
  float s = (mx - mn) / max(mx, 0.0001);
  float pink = (min(c.r, c.b) - c.g) / max(mx, 0.0001);
  float w = smoothstep(0.35, 0.85, l) * smoothstep(0.04, 0.25, pink);
  float cap = mix(1.0, 0.42, w);
  float knee = 0.6 * cap;
  float s2 = s;
  if (s > knee) {
    s2 = knee + (cap - knee) * (1.0 - exp(-(s - knee) / (cap - knee)));
  }
  float k = mix(1.0, s2 / max(s, 0.0001), GRADE_COMPRESS);
  return vec3(l) + (c - vec3(l)) * k;
}

vec3 grade_vibrance(vec3 c, float boost_scale) {
  float mx = max(c.r, max(c.g, c.b));
  float mn = min(c.r, min(c.g, c.b));
  float s = (mx - mn) / max(mx, 0.0001);
  float amt = 1.0 + (GRADE_VIBRANCE - 1.0) * boost_scale * (1.0 - s);
  return mix(vec3(luma(c)), c, amt);
}

#endif

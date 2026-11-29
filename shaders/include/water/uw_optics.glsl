#ifndef INCLUDE_UW_OPTICS
#define INCLUDE_UW_OPTICS 1

// Optics of the view from under water: transmission through the surface, the window weight, the water column light and
// the Calm cap. Include after settings.glsl and uniforms.glsl.

#include "/include/math.glsl"
#include "/include/water/optics.glsl"

// Cosine of the critical angle.
const float UW_CRIT = 0.6612;
// The critical angle in radians, acos(UW_CRIT).
const float UW_CRIT_ANGLE = 0.8483;
const float UW_N = 1.333;

// Unpolarised Fresnel transmission from water to air. c is the cosine of the angle to the surface normal on the water
// side. Zero beyond the critical angle (total internal reflection).
float uw_transmission(float c) {
  float s2 = UW_N * UW_N * (1.0 - c * c);
  if (s2 >= 1.0) {
    return 0.0;
  }
  float ct = sqrt(1.0 - s2);
  float rs = (UW_N * c - ct) / (UW_N * c + ct);
  float rp = (c - UW_N * ct) / (c + UW_N * ct);
  return 1.0 - 0.5 * (rs * rs + rp * rp);
}

// The window edge is the Fresnel transmission averaged over the tilt of the surface, not a tuned smooth step. The tilt is
// gaussian with standard deviation sigma (radians), so the edge widens by itself with rain, with the wet path and with
// Calm. Only the long waves (10, 7 and 5 blocks) tilt the normal, so the edge cannot flicker.
// uw_gauss_cdf is the Abramowitz and Stegun 7.1.26 erf. The closed form below differs from the numeric average by 0.12 at
// most, with the edge width within 10 percent.
float uw_gauss_cdf(float x) {
  float t = 1.0 / (1.0 + 0.3275911 * abs(x) * 0.70710678);
  float y = 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-0.5 * x * x);
  return x >= 0.0 ? 0.5 + 0.5 * y : 0.5 - 0.5 * y;
}

float uw_avg_sigma(float path) {
  float w_turb = 0.03 * (1.0 - exp(-uw_extinction().g * path));
#if UW_CALM
  return 0.14 + 0.04 * rainStrength + w_turb;
#else
  return 0.10 + 0.04 * rainStrength + w_turb;
#endif
}

// Window weight (share of light that leaves the water) at cosine c to the surface normal.
float uw_window_avg(float c, float sigma) {
  float tin = uw_transmission(max(c, UW_CRIT + 0.01));
  return tin * (1.0 - uw_gauss_cdf((acos(clamp(c, 0.0, 1.0)) - UW_CRIT_ANGLE) / (1.1 * sigma)));
}

// Light that the water column scatters into a ray with vertical component ry, seen from vertical depth h below the
// surface. UNDERWATER_MIRROR 0 keeps one constant color. Otherwise it fades with depth, is brighter along flat rays and
// darker toward the floor.
vec3 uw_ambient(float ry, float h) {
#if UNDERWATER_MIRROR == 0
  return uw_scatter();
#else
  float up = saturate(-ry);
  return uw_scatter() * exp(-uw_extinction().g * 1.2 * h) * mix(1.25, 0.35, up);
#endif
}

#ifdef PASS_SCREEN
#if UW_CALM
// Calm: soft compression of the luminance of the sky seen through the surface. The curve is l / sqrt(1 + (l / cap)^2): it
// keeps the order and the contrast of sky and clouds and only bends the bright end toward cap, a multiple of the scatter
// color. The cap factor of 1.6 and the small chroma lift keep the colour.
vec3 uw_calm_cap(vec3 col) {
  float l = max(luma(col), 0.0001);
  float cap = 1.6 * 10.8 * luma(uw_scatter());
  vec3 c = col * inversesqrt(1.0 + (l / cap) * (l / cap));
  return max(mix(vec3(luma(c)), c, 1.2), vec3(0.0));
}
#endif
#endif

#endif

#ifndef INCLUDE_COLOR
#define INCLUDE_COLOR 1

vec3 srgb_to_linear(vec3 c) {
  return pow(max(c, vec3(0.0)), vec3(2.2));
}

vec3 linear_to_display(vec3 c) {
  c = max(c, vec3(0.0));
#if GRADE_SRGB
  vec3 lo = c * 12.92;
  vec3 hi = 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055;
  return mix(hi, lo, vec3(lessThanEqual(c, vec3(0.0031308))));
#else
  return pow(c, vec3(1.0 / 2.2));
#endif
}

vec3 grade_saturation(vec3 c, float boost_scale) {
  // Rain scales a boost down. A choice for less color stays as it is.
  float sat = 1.0 + (GRADE_SATURATION - 1.0) * (GRADE_SATURATION > 1.0 ? boost_scale : 1.0);
  return mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, sat);
}

#endif

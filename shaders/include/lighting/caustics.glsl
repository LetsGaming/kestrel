#ifndef INCLUDE_CAUSTICS
#define INCLUDE_CAUSTICS 1

#if UNDERWATER_CAUSTICS && DIMENSION == 0 && !defined(LOD_PATH)
#define UW_CAUSTICS_ACTIVE 1

// Animated caustic light on surfaces under water, a network of bright lines that drifts with the swell. The raw pattern
// has mean 0.185 and is rescaled to mean 1 and capped at 4, so the gain stays in [0.45, 2.65] and keeps the average light.
float uw_caustic_pattern(vec2 p, float t) {
  vec2 q = p * 1.6;
  q += 0.55 * vec2(sin(q.y * 1.3 + t * wrap_rate(0.9 * UW_CAUSTIC_TS)), sin(q.x * 1.1 - t * wrap_rate(0.8 * UW_CAUSTIC_TS)));
  q += 0.30 * vec2(sin(q.y * 2.3 - t * wrap_rate(1.3 * UW_CAUSTIC_TS) + 1.7), sin(q.x * 2.1 + t * wrap_rate(1.1 * UW_CAUSTIC_TS)));
  float a = sin(q.x * 1.7 + q.y * 0.9 + t * wrap_rate(0.4 * UW_CAUSTIC_TS));
  float b = sin(q.y * 1.9 - q.x * 0.8 - t * wrap_rate(0.5 * UW_CAUSTIC_TS));
  float la = 1.0 - abs(a);
  float lb = 1.0 - abs(b);
  float la3 = la * la * la;
  float lb3 = lb * lb * lb;
  return la3 * la3 + lb3 * lb3;
}

// Gain on the direct sun light of a surface seen while the camera is under water. wxz is the world position of the
// surface. The depth below the water surface comes from the sky light level (on the assumption that water removes about
// one level per block), so no water height is needed. The pattern is shifted along the horizontal part of the refracted sun
// direction by that depth. It fades out at the surface, below about twelve blocks, at night, at low sun and in rain.
float uw_caustic_gain(vec2 wxz, float sky_lm) {
  float depth = (1.0 - sky_lm) * 15.0;
  vec3 s = sun_dir_world();
  float k = 0.55 * UW_CAUSTIC_GAIN_EFF * smoothstep(0.4, 1.5, depth) * (1.0 - smoothstep(8.0, 13.0, depth)) * smoothstep(0.1, 0.35, s.y) * (1.0 - rainStrength);
  if (k <= 0.0) {
    return 1.0;
  }
  float sin_t = sqrt(max(1.0 - s.y * s.y, 0.0)) / 1.333;
  float tan_t = sin_t / sqrt(max(1.0 - sin_t * sin_t, 0.01));
  vec2 hs = s.xz / max(length(s.xz), 0.0001);
  float c = min(uw_caustic_pattern(wxz + hs * (tan_t * depth), frameTimeCounter) * 5.4, 4.0);
  return 1.0 + k * (c - 1.0);
}
#endif

#endif

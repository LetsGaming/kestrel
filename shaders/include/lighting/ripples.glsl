#ifndef INCLUDE_RIPPLES
#define INCLUDE_RIPPLES 1

#include "/include/noise.glsl"

// Returns (dh/dx, dh/dz, crest). Two jittered cell layers of about 2.2 blocks, three ring phases per cell, each with its
// own center and an on/off gate scaled by rain. Rings stay below 0.4 cell radius, so none crosses a cell border. The
// crest is a thin bright line on the ring front. A fast flicker of tiny splash dots adds a faint shimmer.
// RAIN_RING_SOFT 1 uses wider rings (about 0.14 block front, 0.5 block wavelength), a smooth onset, a smaller final radius
// so the tail stays inside the cell, lower slope gain and fewer splash dots.
vec3 wet_ripples(vec2 wp, float t, float rain) {
  vec2 s = vec2(0.0);
  float crest = 0.0;
  for (int k = 0; k < 2; k++) {
    vec2 p = wp * 0.45 + float(k) * vec2(13.7, 5.3);
    vec2 ci = floor(p);
    vec2 f = p - ci - 0.5;
    ivec2 cell = ivec2(ci) + ivec2(k * 101, k * 57);
    float h0 = hash12(cell);
    for (int j = 0; j < 3; j++) {
      ivec2 cj = cell + ivec2(j * 17, j * 29);
      vec2 d = f - (vec2(hash12(cj + ivec2(7, 19)), hash12(cj + ivec2(31, 3))) - 0.5) * 0.2;
      float on = step(hash12(cj + ivec2(53, 11)), 0.25 + 0.75 * rain);
      float age = fract(t * 0.8 + h0 + float(j) * 0.3333);
      float r = length(d);
#if RAIN_RING_SOFT == 1
      float x = r - age * 0.32;
      float fade = (1.0 - age) * (1.0 - age) * smoothstep(0.0, 0.12, age) * on;
      s += d / max(r, 0.001) * (cos(x * 26.0) * exp(-x * x * 130.0) * fade);
      crest += exp(-x * x * 300.0) * fade;
#else
      float x = r - age * 0.4;
      float fade = (1.0 - age) * (1.0 - age) * on;
      s += d / max(r, 0.001) * (cos(x * 60.0) * exp(-x * x * 500.0) * fade);
      crest += exp(-x * x * 1100.0) * fade;
#endif
    }
  }
  vec2 q = wp * 5.0;
  vec2 qi = floor(q);
  ivec2 qc = ivec2(qi);
  float ph = t * 5.0 + hash12(qc) * 7.0;
  int tick = int(floor(ph));
#if RAIN_RING_SOFT == 1
  float spl = step(hash12(qc + ivec2(tick * 37, tick * 11)), 0.02 * rain) * (1.0 - fract(ph));
#else
  float spl = step(hash12(qc + ivec2(tick * 37, tick * 11)), 0.05 * rain) * (1.0 - fract(ph));
#endif
  crest += spl * (1.0 - smoothstep(0.0, 0.22, length(q - qi - 0.5))) * 0.5;
#if RAIN_RING_SOFT == 1
  return vec3(s * 0.55, crest);
#else
  return vec3(s * 0.7, crest);
#endif
}

#endif

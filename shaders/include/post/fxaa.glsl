#ifndef INCLUDE_FXAA
#define INCLUDE_FXAA 1

#include "/include/math.glsl"

#if defined(STAGE_FRAGMENT) && defined(PASS_SCREEN)

vec3 fxaa_fetch(ivec2 q) {
  ivec2 top = ivec2(viewWidth, viewHeight) - ivec2(1);
  return texelFetch(colortex2, clamp(q, ivec2(0), top), 0).rgb;
}

// Edge only 3x3 blur on the display encoded image. Not the full FXAA search; used when TAA is off.
vec3 fxaa_lite(ivec2 px) {
  vec3 m = fxaa_fetch(px);
  vec3 n = fxaa_fetch(px + ivec2(0, 1));
  vec3 s = fxaa_fetch(px + ivec2(0, -1));
  vec3 e = fxaa_fetch(px + ivec2(1, 0));
  vec3 w = fxaa_fetch(px + ivec2(-1, 0));
  float lm = luma(m);
  float ln = luma(n);
  float ls = luma(s);
  float le = luma(e);
  float lw = luma(w);
  float lmax = max(max(ln, ls), max(max(le, lw), lm));
  float lmin = min(min(ln, ls), min(min(le, lw), lm));
  float range = lmax - lmin;
  if (range < max(0.0312, lmax * 0.125)) {
    return m;
  }
  vec3 nw = fxaa_fetch(px + ivec2(-1, 1));
  vec3 ne = fxaa_fetch(px + ivec2(1, 1));
  vec3 sw = fxaa_fetch(px + ivec2(-1, -1));
  vec3 se = fxaa_fetch(px + ivec2(1, -1));
  vec3 avg = (4.0 * m + 2.0 * (n + s + e + w) + nw + ne + sw + se) * (1.0 / 16.0);
  float blend = clamp(abs(luma(avg) - lm) / range, 0.0, 1.0);
  blend = blend * blend * 0.9;
  return mix(m, avg, blend);
}

#endif

#endif

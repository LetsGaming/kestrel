#ifndef INCLUDE_UPSAMPLE
#define INCLUDE_UPSAMPLE 1

// Upsample of the reduced size march buffers (vl.glsl, dimvol.glsl). Include after settings.glsl and uniforms.glsl.

#include "/include/noise.glsl"

#ifdef STAGE_FRAGMENT
// Depth aware 4 tap upsample of a reduced size march buffer (rgb light, a capped view depth of the texel that was
// marched). zf is the capped view depth of the pixel. The tap center moves by a blue noise offset of up to half a texel,
// which turns the texel grid into fine noise instead of bands. A tap marched deeper than this pixel is scaled by the
// squared depth ratio, so a thin pole in front of the sky does not inherit the light of the whole ray behind it. The
// floor term favors the tap closest in depth when all disagree.
vec3 upsample_depth4(sampler2D tex, ivec2 px, vec2 res, float zf) {
  ivec2 hs = textureSize(tex, 0);
  int jf = TAA_ENABLED == 1 ? frameCounter : 0;
  vec2 jit = vec2(blue(px, jf), blue(px + ivec2(113, 71), jf)) - 0.5;
  vec2 p = (vec2(px) + 0.5) / res * vec2(hs) - 0.5 + jit * 0.9;
  ivec2 i0 = ivec2(floor(p));
  vec2 f = p - vec2(i0);
  vec3 sum = vec3(0.0);
  float wsum = 0.0;
  for (int k = 0; k < 4; k++) {
    ivec2 o = ivec2(k & 1, k >> 1);
    vec4 s = texelFetch(tex, clamp(i0 + o, ivec2(0), hs - 1), 0);
    float bw = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
    float rel = min(abs(s.a - zf) / (0.03 * zf + 0.1), 8.0);
    float w = bw * exp2(-rel * 3.0) + 0.002 * exp2(-rel);
    float deep = min(zf / max(s.a, 1.0), 1.0);
    sum += s.rgb * (w * deep * deep);
    wsum += w;
  }
  return sum / wsum;
}
#endif

#endif

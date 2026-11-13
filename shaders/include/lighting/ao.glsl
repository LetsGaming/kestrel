#ifndef INCLUDE_AO
#define INCLUDE_AO 1

#include "/include/math.glsl"

#define AO_POWER 1.4
#define AO_RADIUS_NEAR 1.5
#define AO_RADIUS_GROWTH 0.02
#define AO_MAX_PIXELS 96.0
#define AO_FADE_START 160.0
#define AO_FADE_END 480.0
#define AO_BLOCK_WEIGHT 0.5
#define AO_SKY_Z 60000.0
// FAR_SHADE 2 keeps 60 percent of the occlusion at 480 blocks and fades it out by 3000. Farther pixels use fewer taps
// (see deferred_ao). The trace and the lit pass read the same reach.
#if FAR_SHADE >= 2
#define AO_REACH 3000.0
#define AO_FAR_KEEP 0.6
#define AO_FAR_END 3000.0
#else
#define AO_REACH AO_FADE_END
#endif

// Curve and fade of the filtered visibility. dist is the camera distance of the surface in blocks.
float ao_curve(float vis, float dist) {
  float a = pow(saturate(vis), AO_POWER * AO_STRENGTH);
#if FAR_SHADE >= 2
  float w = mix(AO_FAR_KEEP * far_fade(dist, AO_FADE_END, AO_FAR_END), 1.0, far_fade(dist, AO_FADE_START, AO_FADE_END));
  return mix(1.0, a, w);
#else
  return mix(1.0, a, far_fade(dist, AO_FADE_START, AO_FADE_END));
#endif
}

// Sky ambient: min against the vertex AO (both measure the same corner at different scales, so a product would count it twice).
// Sky weight follows the sky light so cave interiors keep their own light.
float ao_sky_term(float ssao, float ao_vertex, float sky_light) {
  return min(ao_vertex * ao_vertex, mix(1.0, ssao, smoothstep(0.1, 0.7, sky_light)));
}

float ao_block_term(float ssao) {
  return mix(1.0, ssao, AO_BLOCK_WEIGHT);
}

#if AO_QUALITY > 0 && defined(PASS_SCREEN) && defined(STAGE_FRAGMENT) && !defined(AO_PASS_WRITE)

uniform sampler2D colortex4;

// colortex4 (half size): r visibility, g view depth of the full size texel 2p that the half texel p was traced from.
// 3x3 half texel window around the nearest half texel. Weights: spatial gaussian, then distance of each tap from the
// tangent plane of the shaded pixel, so a slope does not reject its own neighbours and an edge rejects the other side.
float ao_filtered(ivec2 px, vec3 n_view, vec3 vp) {
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 top = ivec2(res) - 1;
  ivec2 hmax = textureSize(colortex4, 0) - 1;
  ivec2 hn = (px + 1) >> 1;
  vec2 proj = vec2(gbufferProjection[0][0], gbufferProjection[1][1]);
  float tol = 0.01 * -vp.z + 0.03;
  float acc = 0.0;
  float wsum = 0.0;
  float center = 1.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      ivec2 hp = clamp(hn + ivec2(i, j), ivec2(0), hmax);
      vec2 d = texelFetch(colortex4, hp, 0).rg;
      ivec2 sp = min(hp * 2, top);
      vec2 dp = vec2(sp - px);
      vec2 ndc = taa_unjitter_uv((vec2(sp) + 0.5) / res) * 2.0 - 1.0;
      vec3 pt = vec3(ndc / proj * d.g, -d.g);
      float w = exp(-dot(dp, dp) * 0.125 - abs(dot(n_view, pt - vp)) / tol);
      acc += w * d.r;
      wsum += w;
      if (i == 0 && j == 0) {
        center = d.r;
      }
    }
  }
  return wsum > 1e-4 ? acc / wsum : center;
}

#endif

#endif

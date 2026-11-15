#ifndef INCLUDE_AO
#define INCLUDE_AO 1

#include "/include/math.glsl"

#define AO_POWER 1.4
#define AO_RADIUS_NEAR 1.5
#define AO_RADIUS_GROWTH 0.02
#define AO_MAX_PIXELS 96.0
#define AO_FADE_START 160.0
#define AO_FADE_END 480.0
#define AO_SKY_Z 60000.0
// Spatial falloff of the lit pass filter. The traced slice angles repeat every 3x3 half texels, so equal weights cancel the
// pattern exactly on flat surfaces; a strong falloff leaves the weight imbalance as grain on block faces.
#define AO_FILTER_SPATIAL 0.02
// Foliage (leaves, grass, plants) is a poor AO receiver and a poor occluder: thin cutout quads, no real contact shadow.
// Receiver strength, share of the occlusion a foliage tap adds to the horizon, loose depth weight (per block of distance)
// and floor weight of the foliage filter.
#define AO_FOLIAGE_STRENGTH 0.25
#define AO_FOLIAGE_OCCLUDER 0.3
#define AO_FOLIAGE_DEPTH_TOL 0.1
#define AO_FOLIAGE_FLOOR 0.1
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

// Block light and colored light are bright near a lamp, so any residual pattern of the half size trace shows there as dots.
// The default weight 0 keeps them out of the AO. The option stays for those who want contact shading in torch light.
float ao_block_term(float ssao) {
  return mix(1.0, ssao, AO_BLOCK_WEIGHT);
}

#if AO_QUALITY > 0 && defined(PASS_SCREEN) && defined(STAGE_FRAGMENT) && !defined(AO_PASS_WRITE)

uniform sampler2D colortex4;

// colortex4 (half size): r visibility, g view depth of the full size texel 2p that the half texel p was traced from.
// The sign of g marks foliage (GB_FLAG_FOLIAGE); sky stores +AO_SKY_Z.
// 3x3 half texel window around the nearest half texel.
// Terrain: spatial gaussian, then distance of each tap from the tangent plane of the shaded pixel, so a slope does not
// reject its own neighbours and an edge rejects the other side.
// Foliage: blades are thin cutout quads with depth jumps of a block between neighbours, so plane weights reject every tap
// and the per pixel slice pattern survives. A foliage pixel therefore uses a loose depth weight, no spatial falloff (equal
// weights cancel the 3x3 slice pattern exactly) and a floor weight, so it never keeps only its own sample.
float ao_filtered(ivec2 px, vec3 n_view, vec3 vp, bool foliage) {
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 top = ivec2(res) - 1;
  ivec2 hmax = textureSize(colortex4, 0) - 1;
  ivec2 hn = (px + 1) >> 1;
  vec2 proj = vec2(gbufferProjection[0][0], gbufferProjection[1][1]);
  float zc = -vp.z;
  float tol = 0.01 * zc + 0.03;
  float ftol = AO_FOLIAGE_DEPTH_TOL * zc + 0.5;
  float acc = 0.0;
  float wsum = 0.0;
  float center = 1.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      ivec2 hp = clamp(hn + ivec2(i, j), ivec2(0), hmax);
      vec2 d = texelFetch(colortex4, hp, 0).rg;
      bool tap_foliage = d.g < 0.0;
      float zt = abs(d.g);
      float w;
      if (foliage) {
        w = exp(-abs(zt - zc) / ftol) * (tap_foliage ? 1.0 : 0.25);
        w = max(w, AO_FOLIAGE_FLOOR);
      } else {
        ivec2 sp = min(hp * 2, top);
        vec2 dp = vec2(sp - px);
        vec2 ndc = taa_unjitter_uv((vec2(sp) + 0.5) / res) * 2.0 - 1.0;
        vec3 pt = vec3(ndc / proj * zt, -zt);
        w = exp(-dot(dp, dp) * AO_FILTER_SPATIAL - abs(dot(n_view, pt - vp)) / tol);
        w *= tap_foliage ? 0.3 : 1.0;
      }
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

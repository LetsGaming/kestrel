#ifndef INCLUDE_WATER_REFRACT
#define INCLUDE_WATER_REFRACT 1

// The refracted view of the scene behind a water surface, and the colortex11 sampler with its hand mask. Include after settings.glsl and uniforms.glsl.

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/sky/skymap.glsl"
#include "/include/water/optics.glsl"

#ifdef PASS_SCREEN
#if DIMENSION == 0 && WATER_QUALITY >= 1
#define REFRACT_ACTIVE 1

// Wave slope written by the water program: 0.5 plus the slope in both channels, 0 where there is no water.
uniform sampler2D colortex11;

// Alpha of colortex11 is the hand mask: the first person arm and held items write 1.
bool water_hand_px(ivec2 q) {
  return texelFetch(colortex11, q, 0).a > 0.5;
}

// Pixel of the opaque scene that is seen through the water at px. Returns px when there is no water or when
// WATER_REFRACTION is 0. The offset is the small angle shift of a refracted ray (about a quarter of the slope times the
// path), with the slope capped at three times WATER_SLOPE_BASE, the path weight peaking at 2.5 blocks and fading for
// deeper water (the absorption hides it there), and the result limited to 0.8 percent of the screen. A sample is
// rejected when it is not seen through water, when it is the sky where px is not or the other way round, or when it
// lies in front of the water surface; the offset is then halved once and tried again before px is used.
// tint is the hue shift of the scene seen through the water at px, computed from the same path length: the water layer
// already weights the scene by the scalar transmittance (water_trans_scalar), so this is the per channel Beer-Lambert
// transmittance divided by that scalar. Red fades first, then green, and the brightness stays with the alpha blend.
// It is 1 where there is no water and while the camera is under water.
ivec2 water_refract_px(ivec2 px, out vec3 tint) {
  tint = vec3(1.0);
  vec2 pk = texelFetch(colortex11, px, 0).rg;
  if (pk.r < 0.01) {
    return px;
  }
  vec2 res = vec2(viewWidth, viewHeight);
  float d0 = texelFetch(depthtex0, px, 0).r;
  float d1 = texelFetch(depthtex1, px, 0).r;
  vec3 vp0 = view_pos_from_depth((vec2(px) + 0.5) / res, d0);
  float dist0 = length(vp0);
  float thick = d1 >= 1.0 ? 64.0 : clamp(length(view_pos_from_depth((vec2(px) + 0.5) / res, d1)) - dist0, 0.0, 64.0);
  if (isEyeInWater == 0) {
    vec3 tr = water_transmittance(thick);
    tint = mix(tr / max(water_trans_scalar(tr), 0.0001), vec3(1.0), water_lod_k(dist0));
  }
  if (WATER_REFRACTION <= 0.0) {
    return px;
  }
  vec2 sl = pk - 0.5;
  sl /= max(1.0, length(sl) / (3.0 * WATER_SLOPE_BASE));
  float depth_w = thick * exp(-0.4 * thick);
  vec3 dv = mat3(gbufferModelView) * vec3(-sl.x, 0.0, -sl.y);
  float k = 0.25 * depth_w * WATER_REFRACTION * far_fade(dist0, 60.0, 200.0) / max(-vp0.z, 0.5);
  vec2 off = clamp(dv.xy * k * vec2(gbufferProjection[0][0], gbufferProjection[1][1]) * 0.5, vec2(-0.008), vec2(0.008));
  for (int i = 0; i < 2; i++) {
    ivec2 q = clamp(px + ivec2(floor(off * res + 0.5)), ivec2(0), ivec2(res) - 1);
    float dq = texelFetch(depthtex1, q, 0).r;
    bool water_q = texelFetch(colortex11, q, 0).r >= 0.01;
    water_q = water_q && !water_hand_px(q);
    bool sky_ok = (dq >= 1.0) == (d1 >= 1.0);
    bool behind = dq >= 1.0 || length(view_pos_from_depth((vec2(q) + 0.5) / res, dq)) >= dist0 - 0.2;
    if (water_q && sky_ok && behind) {
      return q;
    }
    off *= 0.5;
  }
  return px;
}
#endif
#endif

#endif

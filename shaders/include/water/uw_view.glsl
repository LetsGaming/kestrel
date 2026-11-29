#ifndef INCLUDE_UW_VIEW
#define INCLUDE_UW_VIEW 1

// The screen functions of the view from under water, for the composite pass. Include after settings.glsl and
// uniforms.glsl.

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/water/uw_optics.glsl"
#include "/include/water/uw_surface.glsl"
#include "/include/water/uw_clear.glsl"
#include "/include/water/uw_combined.glsl"

#if DIMENSION == 0
// The lens wobble of the eye under water (UNDERWATER_DISTORT): the screen pixel that px shows.
ivec2 uw_distort_px(ivec2 px) {
  vec2 res = vec2(viewWidth, viewHeight);
  vec2 uv = (vec2(px) + 0.5) / res;
  float tm = frameTimeCounter;
  vec2 w = vec2(sin(uv.y * 23.0 + tm * wrap_rate(0.9)) + sin(uv.y * 9.0 - tm * wrap_rate(0.6)),
                cos(uv.x * 19.0 + tm * wrap_rate(0.8)) + cos(uv.x * 7.0 + tm * wrap_rate(0.5))) * 0.0011;
  return clamp(ivec2((uv + w) * res), ivec2(0), ivec2(res) - 1);
}

// The view from under water at the pixel spx, which has no opaque geometry behind the surface. scene is its colour in
// colortex0.
vec3 uw_view(ivec2 spx, vec3 scene) {
  vec3 vp = view_pos_from_depth((vec2(spx) + 0.5) / vec2(viewWidth, viewHeight), 1.0);
  vec3 dwc = normalize(view_dir_to_world(vp));
  float d0c = texelFetch(depthtex0, spx, 0).r;
  if (d0c < 1.0 && dwc.y > 0.0) {
    float pathc = clamp(length(view_pos_from_depth((vec2(spx) + 0.5) / vec2(viewWidth, viewHeight), d0c)), 0.25, 60.0);
#if UW_COMBINED
    vec2 slL, slS;
    uw_slope_split((cameraPosition.xz + dwc.xz * pathc) * UW_COMB_WAVE_SCALE, pathc, dwc.y, slL, slS);
    vec2 sle = (slL + 0.5 * slS) * 1.4;
    sle /= max(1.0, length(sle) / UW_COMB_SLOPE_MAX);
    vec3 nwc = normalize(vec3(-sle.x, 1.0, -sle.y));
    float wh;
    vec2 wg, wd;
    uw_wave_field((cameraPosition.xz + dwc.xz * pathc) * UW_COMB_WAVE_SCALE, WATER_WAVE_SPEED * UW_COMB_TIME, water_footprint(pathc, dwc.y) * UW_COMB_WAVE_SCALE, wh, wg, wd);
    vec3 voc = mat3(gbufferModelView) * vec3(wd.x, 0.0, wd.y);
    float depc = pathc * dwc.y;
    float pxs = viewHeight / 1440.0;
    vec2 offv = voc.xy * (uw_comb_ripple_px(depc, dwc.y) * pxs);
    offv /= sqrt(1.0 + dot(offv, offv) / sq(UW_COMB_RIPPLE_MAX * pxs));
    ivec2 qc = clamp(spx + ivec2(floor(offv + 0.5)), ivec2(0), ivec2(viewWidth, viewHeight) - 1);
#else
    vec3 nwc = uw_normal(dwc, pathc);
    vec3 voc = mat3(gbufferModelView) * vec3(nwc.x, 0.0, nwc.z);
    ivec2 qc = clamp(spx + ivec2(voc.xy * UW_CLEAR_RIPPLE_PX), ivec2(0), ivec2(viewWidth, viewHeight) - 1);
#endif
    if (texelFetch(depthtex1, qc, 0).r >= 1.0) {
      scene = texelFetch(colortex0, qc, 0).rgb;
    }
#if UW_COMBINED
    scene = uw_combined_apply(scene, dwc, nwc, wg, wh, pathc, depc);
#else
    scene = uw_clear_apply(scene, pathc);
#endif
  } else {
    scene = uw_ambient(dwc.y, 2.0);
  }
  return scene;
}
#endif

#endif

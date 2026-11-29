#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#if VL_QUALITY > 0 && DIMENSION == 0
#include "/include/post/vl.glsl"
#endif
#include "/include/post/dimvol.glsl"
#include "/include/post/nether.glsl"
#include "/include/water_view.glsl"
#include "/include/ssr.glsl"

layout(location = 0) out vec4 out_color;

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
#if DIMENSION == 0
  if (isEyeInWater == 1 && UW_DISTORT_EFF > 0) {
    vec2 res = vec2(viewWidth, viewHeight);
    vec2 uv = (vec2(px) + 0.5) / res;
    float tm = frameTimeCounter;
    vec2 w = vec2(sin(uv.y * 23.0 + tm * wrap_rate(0.9)) + sin(uv.y * 9.0 - tm * wrap_rate(0.6)),
                  cos(uv.x * 19.0 + tm * wrap_rate(0.8)) + cos(uv.x * 7.0 + tm * wrap_rate(0.5))) * 0.0011;
    px = clamp(ivec2((uv + w) * res), ivec2(0), ivec2(res) - 1);
  }
#endif
  vec4 t = texelFetch(colortex3, px, 0);
  bool hand_px = false;
#if defined(REFRACT_ACTIVE)
  hand_px = water_hand_px(px);
#endif
#ifdef SSR_ACTIVE
  vec4 pk11 = texelFetch(colortex11, px, 0);
  if (pk11.r > 0.01 && !hand_px) {
    t.rgb += ssr_water(px, pk11, t.rgb) * effect_clear();
  }
#endif
  ivec2 spx = px;
  vec3 scene_tint = vec3(1.0);
#ifdef REFRACT_ACTIVE
  if (!hand_px) {
    spx = water_refract_px(px, scene_tint);
  }
#endif
#ifdef NETHER_SHIMMER_ACTIVE
  spx = nether_shimmer_px(spx);
#endif
  vec3 scene = texelFetch(colortex0, spx, 0).rgb * scene_tint;
#if DIMENSION == 0
  if (isEyeInWater == 1 && texelFetch(depthtex1, spx, 0).r >= 1.0) {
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
    scene *= effect_clear();
  }
#endif
#ifdef VL_ACTIVE
  if (!hand_px && vl_gate() > 0.0) {
    scene += vl_upsample(px) * effect_clear();
  }
#endif
#ifdef DIMVOL_ACTIVE
  if (isEyeInWater == 0) {
    scene += dimvol_upsample(px) * effect_clear();
  }
#endif
#ifdef NETHERVOL_ACTIVE
  scene = mix(scene, nethervol_apply(scene, px), effect_clear());
#endif
#ifdef NETHER_EMBERS_ACTIVE
  if (isEyeInWater == 0) {
    vec2 res_e = vec2(viewWidth, viewHeight);
    float d_e = texelFetch(depthtex1, px, 0).r;
    vec3 rel_e = view_to_world_rel(view_pos_from_depth((vec2(px) + 0.5) / res_e, d_e >= 1.0 ? 1.0 : d_e));
    scene += nether_embers(normalize(rel_e), d_e >= 1.0 ? 1.0e4 : length(rel_e)) * effect_clear();
  }
#endif
  out_color = vec4(hdr_safe(scene * (1.0 - t.a) + t.rgb), 1.0);
}

#endif

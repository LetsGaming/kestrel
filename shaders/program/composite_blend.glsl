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
#include "/include/water/uw_view.glsl"
#include "/include/ssr.glsl"

layout(location = 0) out vec4 out_color;

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
#if DIMENSION == 0
  if (isEyeInWater == 1 && UW_DISTORT_EFF > 0) {
    px = uw_distort_px(px);
  }
#endif
  vec4 t = texelFetch(colortex3, px, 0);
  bool hand_px = false;
#if defined(REFRACT_ACTIVE)
  hand_px = water_hand_px(px);
#endif
#ifdef SSR_ACTIVE
  vec4 pk11 = texelFetch(colortex11, px, 0);
  if (pk11.r > WATER_PK_MIN && !hand_px) {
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
    scene = uw_view(spx, scene);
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

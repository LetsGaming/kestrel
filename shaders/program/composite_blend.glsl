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

#if UW_PHYS && !UW_SKYVIEW && UNDERWATER_MIRROR >= 1 && !defined(UWMAP_ACTIVE)
// Mirror color of the surface seen from below at px with layer color t: the ambient color of the layer, mixed with a
// copy of the shaded scene, blurred mostly vertically, taken eight blocks along the reflected ray with a calmed normal (30 percent of the ripple tilt, so the lookup does not break into horizontal bands). This is a fixed distance stand in for a
// reflection, with no depth test. Fades out where the sample leaves the screen or lands on the sky.
vec3 uw_mirror_hint(ivec2 px, vec4 t) {
  float d0 = texelFetch(depthtex0, px, 0).r;
  float d1 = texelFetch(depthtex1, px, 0).r;
  if (d0 >= d1) {
    return t.rgb;
  }
  vec3 vp = view_pos_from_depth((vec2(px) + 0.5) / vec2(viewWidth, viewHeight), d0);
  float path = length(vp);
  vec3 dw = view_dir_to_world(vp / path);
  if (dw.y <= 0.0) {
    return t.rgb;
  }
  vec3 rm = reflect(dw, -normalize(mix(vec3(0.0, 1.0, 0.0), uw_normal(dw, clamp(path, 0.25, 80.0)), 0.3)));
  vec4 hp = gbufferProjection * vec4(vp + mat3(gbufferModelView) * rm * 8.0, 1.0);
  if (hp.w <= 0.1) {
    return t.rgb;
  }
  vec2 s = hp.xy / hp.w * 0.5 + 0.5;
  float edge = smoothstep(0.0, 0.08, min(min(s.x, 1.0 - s.x), min(s.y, 1.0 - s.y)));
  ivec2 res = ivec2(viewWidth, viewHeight);
  ivec2 q = clamp(ivec2(s * vec2(res)), ivec2(0), res - 1);
  if (edge <= 0.0 || texelFetch(depthtex1, q, 0).r >= 1.0) {
    return t.rgb;
  }
  vec3 c = texelFetch(colortex0, q, 0).rgb * 0.28;
  for (int i = 0; i < 6; i++) {
    ivec2 o = ivec2(((i & 1) == 0 ? 7 : -7) * (1 + (i >> 1)), (2 * i - 5) * 5);
    c += texelFetch(colortex0, clamp(q + o, ivec2(0), res - 1), 0).rgb * 0.12;
  }
  c = water_soft_luma(c, 1.5) * exp(-uw_extinction() * path);
  vec3 m = t.rgb / max(t.a, 0.001);
  return max(t.rgb + t.a * 0.6 * edge * (c - m), vec3(0.0));
}
#endif

#ifdef UWMAP_ACTIVE
// Water surface seen from below at px with layer color t: the mirror color is the map mirror times the Fresnel
// reflectance in t.a. Same rules as the other mirror values for where the surface is visible.
vec3 uw_map_mirror_px(ivec2 px, vec4 t) {
  float d0 = texelFetch(depthtex0, px, 0).r;
  float d1 = texelFetch(depthtex1, px, 0).r;
  if (d0 >= d1) {
    return t.rgb;
  }
  vec3 vp = view_pos_from_depth((vec2(px) + 0.5) / vec2(viewWidth, viewHeight), d0);
  float path = length(vp);
  vec3 dw = view_dir_to_world(vp / path);
  if (dw.y <= 0.0) {
    return t.rgb;
  }
  float pc = clamp(path, 0.25, 80.0);
  float wt = smoothstep(0.04, 0.1, t.a);
  vec3 m = wt > 0.0 ? uw_map_mirror(px, dw, uw_normal(dw, pc), pc, wt) : uw_mirror_analytic(max(dw.y, 0.05), pc);
  float off = (degrees(acos(clamp(dw.y, -1.0, 1.0))) - 48.6) / 4.0;
#if UW_NAT || UW_AVG
#elif UNDERWATER_WINDOW_FILTER
  m += uw_scatter() * (3.0 * uw_rim(dw.y));
#else
  m += uw_scatter() * (3.0 * exp(-off * off) * step(0.0, off));
#endif
  return m * t.a;
}
#endif

#if UW_PHYS && !UW_SKYVIEW && (UNDERWATER_MIRROR == 2 || UNDERWATER_MIRROR == 4) && defined(SSR_ACTIVE)
// Water surface seen from below at px with layer color t: the mirror color in t is replaced by the screen space
// reflection of the lake bed and walls where the march hits. The reflected light also crossed the wet path to the
// surface, approximated by the eye to surface path; the scene color already holds the absorption from the eye. The hit
// fades out for grazing rays and for surface points beyond 25 blocks, where the path is clamped and the absorption
// would turn the hit black.
vec3 uw_ssr_mirror(ivec2 px, vec4 t) {
  float d0 = texelFetch(depthtex0, px, 0).r;
  float d1 = texelFetch(depthtex1, px, 0).r;
  if (d0 >= d1) {
    return t.rgb;
  }
  vec3 vp = view_pos_from_depth((vec2(px) + 0.5) / vec2(viewWidth, viewHeight), d0);
  float path = clamp(length(vp), 0.25, 80.0);
  vec3 dw = view_dir_to_world(normalize(vp));
  float gate = smoothstep(0.08, 0.3, dw.y) * (1.0 - smoothstep(25.0, 50.0, length(vp)));
  if (gate <= 0.0) {
    return t.rgb;
  }
  vec3 nw = uw_normal(dw, path);
  vec3 rm = reflect(dw, -nw);
#if TAA_ENABLED
  float jit = blue(px, frameCounter);
#else
  float jit = blue(px, 0);
#endif
  vec4 h = ssr_trace(vp, mat3(gbufferModelView) * rm, jit);
  vec3 hit = water_soft_luma(h.rgb, SSR_HDR_CAP) * exp(-uw_extinction() * path);
  vec3 m = t.rgb / max(t.a, 0.001);
  return max(t.rgb + t.a * h.a * gate * (hit - m), vec3(0.0));
}
#endif

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
#if DIMENSION == 0
  if (isEyeInWater == 1 && UW_DISTORT_EFF > 0 && (UW_DISTORT_EFF < 2 || UNDERWATER_WINDOW < 2)) {
    vec2 res = vec2(viewWidth, viewHeight);
    vec2 uv = (vec2(px) + 0.5) / res;
    float tm = frameTimeCounter;
    vec2 w = vec2(sin(uv.y * 23.0 + tm * wrap_rate(0.9)) + sin(uv.y * 9.0 - tm * wrap_rate(0.6)),
                  cos(uv.x * 19.0 + tm * wrap_rate(0.8)) + cos(uv.x * 7.0 + tm * wrap_rate(0.5))) * 0.0011;
    px = clamp(ivec2((uv + w) * res), ivec2(0), ivec2(res) - 1);
  }
#if UW_PHYS && !UW_SKYVIEW && UW_DISTORT_EFF == 2
  if (isEyeInWater == 1) {
    ivec2 pw = uw_wobble_px(px);
    if (texelFetch(depthtex1, px, 0).r >= 1.0 && texelFetch(depthtex1, pw, 0).r >= 1.0) {
      px = pw;
    }
  }
#endif
#endif
  vec4 t = texelFetch(colortex3, px, 0);
  bool hand_px = false;
#if defined(REFRACT_ACTIVE)
  hand_px = water_hand_px(px);
#endif
#ifdef SSR_ACTIVE
  vec4 pk11 = texelFetch(colortex11, px, 0);
  if (pk11.r > 0.01 && !hand_px) {
    t.rgb += ssr_water(px, pk11, t.rgb);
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
#if UW_SKYVIEW
    vec3 dwc = normalize(view_dir_to_world(vp));
    float d0c = texelFetch(depthtex0, spx, 0).r;
    if (d0c < 1.0 && dwc.y > 0.0) {
      float pathc = clamp(length(view_pos_from_depth((vec2(spx) + 0.5) / vec2(viewWidth, viewHeight), d0c)), 0.25, 60.0);
#if UW_COMBINED
      vec2 slL, slS;
      uw_slope_split(cameraPosition.xz + dwc.xz * (pathc * UW_COMB_WAVE_SCALE), pathc, dwc.y, slL, slS);
      vec2 sle = (slL + 0.5 * slS) * 1.4;
      sle /= max(1.0, length(sle) / UW_COMB_SLOPE_MAX);
      vec3 nwc = normalize(vec3(-sle.x, 1.0, -sle.y));
      float wh;
      vec2 wg, wd;
      uw_wave_field(cameraPosition.xz + dwc.xz * (pathc * UW_COMB_WAVE_SCALE), frameTimeCounter * WATER_WAVE_SPEED * UW_COMB_TIME, water_footprint(pathc, dwc.y) * UW_COMB_WAVE_SCALE, wh, wg, wd);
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
#elif UW_PHYS
    scene = uw_sky_pixel(spx, normalize(view_dir_to_world(vp)));
#elif UNDERWATER_WINDOW > 0
    float d0 = texelFetch(depthtex0, spx, 0).r;
    float path = d0 < 1.0 ? clamp(length(view_pos_from_depth((vec2(spx) + 0.5) / vec2(viewWidth, viewHeight), d0)), 0.25, 40.0) : 2.0;
    scene = uw_view_window(normalize(view_dir_to_world(vp)), path);
#else
    scene = uw_view(normalize(view_dir_to_world(vp)));
#endif
  }
#endif
#if UW_PHYS && !UW_SKYVIEW && UNDERWATER_MIRROR >= 1 && !defined(UWMAP_ACTIVE)
  if (isEyeInWater == 1 && t.a > 0.02) {
    t.rgb = uw_mirror_hint(spx, t);
  }
#endif
#ifdef UWMAP_ACTIVE
#if DEBUG_VIEW == 34
  uw_dbg_w = -1.0;
#endif
  if (isEyeInWater == 1 && t.a > 0.02) {
    t.rgb = uw_map_mirror_px(spx, t);
  }
#if DEBUG_VIEW == 32 || DEBUG_VIEW == 33
  {
    ivec2 hs = textureSize(colortex14, 0);
    vec4 mv = texelFetch(colortex14, min(ivec2((vec2(px) + 0.5) / vec2(viewWidth, viewHeight) * vec2(hs)), hs - 1), 0);
    scene = DEBUG_VIEW == 32 ? mv.rgb : vec3(mv.a);
    t = vec4(0.0);
  }
#endif
#if DEBUG_VIEW == 35
  {
    ivec2 hs = textureSize(colortex14, 0);
    int band = px.y / hs.y;
    if (px.x < hs.x && band < 3) {
      ivec2 m = ivec2(px.x, px.y - band * hs.y);
      vec4 mv = texelFetch(colortex14, m, 0);
      float dd = texelFetch(colortex15, m, 0).r;
      scene = band == 0 ? (mv.a > 0.0 ? vec3(1.0 - mv.a, mv.a, 0.0) : vec3(0.0, 0.0, 0.3)) : (band == 1 ? mv.rgb : vec3(dd / 16.0));
      t = vec4(0.0);
    }
  }
#endif
#if DEBUG_VIEW == 34
  if (isEyeInWater == 1 && uw_dbg_w >= 0.0) {
    scene = (((px.x >> 4) + (px.y >> 4)) & 1) == 0 ? uw_dbg_m : vec3(uw_dbg_w);
    t = vec4(0.0);
  }
#endif
#endif
#if UW_PHYS && !UW_SKYVIEW && (UNDERWATER_MIRROR == 2 || UNDERWATER_MIRROR == 4) && defined(SSR_ACTIVE)
  if (isEyeInWater == 1 && t.a > 0.02) {
    t.rgb = uw_ssr_mirror(spx, t);
  }
#endif
#ifdef VL_ACTIVE
  if (!hand_px && vl_gate() > 0.0) {
    scene += vl_upsample(px);
  }
#endif
#ifdef DIMVOL_ACTIVE
  if (isEyeInWater == 0) {
    scene += dimvol_upsample(px);
  }
#endif
#ifdef NETHERVOL_ACTIVE
  scene = nethervol_apply(scene, px);
#endif
#ifdef NETHER_EMBERS_ACTIVE
  if (isEyeInWater == 0) {
    vec2 res_e = vec2(viewWidth, viewHeight);
    float d_e = texelFetch(depthtex1, px, 0).r;
    vec3 rel_e = view_to_world_rel(view_pos_from_depth((vec2(px) + 0.5) / res_e, d_e >= 1.0 ? 1.0 : d_e));
    scene += nether_embers(normalize(rel_e), d_e >= 1.0 ? 1.0e4 : length(rel_e));
  }
#endif
#if defined(DIMVOL_ACTIVE) && (DEBUG_VIEW == 29 || DEBUG_VIEW == 30)
  scene = dimvol_upsample(px) * (DEBUG_VIEW == 29 ? 8.0 : 1.0);
  t.a = 0.0;
  t.rgb = vec3(0.0);
#endif
#if defined(NETHERVOL_ACTIVE) && (DEBUG_VIEW == 29 || DEBUG_VIEW == 30)
  {
    vec4 nv = nethervol_fetch(px);
    scene = DEBUG_VIEW == 29 ? nv.rgb * 8.0 : vec3(nv.a);
    t.a = 0.0;
    t.rgb = vec3(0.0);
  }
#endif
  out_color = vec4(hdr_safe(scene * (1.0 - t.a) + t.rgb), 1.0);
}

#endif

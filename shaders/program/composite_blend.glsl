#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#if VL_QUALITY > 0 && DIMENSION == 0
#include "/include/post/vl.glsl"
#endif
#include "/include/water_view.glsl"
#include "/include/ssr.glsl"

layout(location = 0) out vec4 out_color;

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
#if DIMENSION == 0
  if (isEyeInWater == 1 && UNDERWATER_DISTORT > 0) {
    vec2 res = vec2(viewWidth, viewHeight);
    vec2 uv = (vec2(px) + 0.5) / res;
    float tm = frameTimeCounter;
    vec2 w = vec2(sin(uv.y * 23.0 + tm * 0.9) + sin(uv.y * 9.0 - tm * 0.6),
                  cos(uv.x * 19.0 + tm * 0.8) + cos(uv.x * 7.0 + tm * 0.5)) * 0.0011;
    px = clamp(ivec2((uv + w) * res), ivec2(0), ivec2(res) - 1);
  }
#endif
  vec4 t = texelFetch(colortex3, px, 0);
#ifdef SSR_ACTIVE
  vec4 pk11 = texelFetch(colortex11, px, 0);
  if (pk11.r > 0.01) {
    t.rgb += ssr_water(px, pk11, t.rgb);
  }
#endif
  ivec2 spx = px;
  vec3 scene_tint = vec3(1.0);
#ifdef REFRACT_ACTIVE
  spx = water_refract_px(px, scene_tint);
#endif
  vec3 scene = texelFetch(colortex0, spx, 0).rgb * scene_tint;
#if DIMENSION == 0
  if (isEyeInWater == 1 && texelFetch(depthtex1, spx, 0).r >= 1.0) {
    vec3 vp = view_pos_from_depth((vec2(spx) + 0.5) / vec2(viewWidth, viewHeight), 1.0);
    scene = uw_view(normalize(view_dir_to_world(vp)));
  }
#endif
#ifdef VL_ACTIVE
  if (vl_gate() > 0.0) {
    scene += vl_upsample(px);
  }
#endif
  out_color = vec4(hdr_safe(scene * (1.0 - t.a) + t.rgb), 1.0);
}

#endif

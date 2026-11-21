#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/post/post_uniforms.glsl"
#include "/include/sky/fog.glsl"
#include "/include/uw_map.glsl"

layout(location = 0) out vec4 out_col;
layout(location = 1) out vec4 out_depth;

// Writes the underwater direction map (see uw_map.glsl). Runs after the lighting pass, so colortex0 holds the shaded
// opaque scene with the water fog from the eye. A texel is refreshed from the screen where its direction is on screen
// (eight taps over the texel footprint, so a texel does not flicker with single pixels) and keeps its history elsewhere.
// The history is read along the direction that showed the same point from the previous eye position (one fixed point
// step with the stored depth). The map is cleared whenever the eye is not under water or jumped.
#if UNDERWATER_MAP_SMOOTH
#define UW_EDGE_FADE 0.13
#define UW_FILL_RATE 0.12
#else
#define UW_EDGE_FADE 0.05
#define UW_FILL_RATE 1.0
#endif

void main() {
#ifdef UWMAP_ACTIVE
  ivec2 px = ivec2(gl_FragCoord.xy);
  ivec2 hs = textureSize(colortex14, 0);
  vec3 dlt = cameraPosition - previousCameraPosition;
  float spd = length(dlt);
  if (isEyeInWater != 1 || spd > 24.0) {
    out_col = vec4(0.0);
    out_depth = vec4(0.0);
    return;
  }
  vec3 d = uw_map_dir((vec2(px) + 0.5) / vec2(hs));
  vec4 h = texelFetch(colortex14, px, 0);
  float hd = texelFetch(colortex15, px, 0).r;
  if (h.a > 0.001) {
    float len = d.y < -0.02 ? clamp(hd / -d.y, 0.5, 160.0) : 160.0;
    vec3 dn = normalize(d * len + dlt);
    ivec2 q = uw_map_px(dn);
#if UNDERWATER_MAP_SMOOTH
    vec4 hb = uw_map_bilinear(uw_map_uv(dn));
    h = vec4(hb.rgb / max(hb.a, 0.0001), hb.a);
#else
    h = texelFetch(colortex14, q, 0);
#endif
#if UNDERWATER_WINDOW_FILTER && UNDERWATER_MAP_SMOOTH
    hd = uw_map_dc(uw_map_uv(dn)).x;
#else
    hd = texelFetch(colortex15, q, 0).r;
#endif
    h.a *= 1.0 - 0.04 * smoothstep(0.02, 0.4, spd);
  }

  vec3 vd = mat3(gbufferModelView) * d;
  vec3 acc = vec3(0.0);
  float dsum = 0.0;
  float wsum = 0.0;
  float edge = 0.0;
  if (vd.z < -0.05) {
    vec4 clip = gbufferProjection * vec4(vd, 1.0);
    vec2 s = clip.xy / clip.w * 0.5 + 0.5;
    edge = smoothstep(0.0, UW_EDGE_FADE, min(min(s.x, 1.0 - s.x), min(s.y, 1.0 - s.y)));
    if (edge > 0.0) {
      vec2 res = vec2(viewWidth, viewHeight);
      float rho = 0.5 * max(6.2831853 / float(hs.x) * max(sqrt(max(1.0 - d.y * d.y, 0.0)), 0.3), (UW_MAP_EL1 - UW_MAP_EL0) / float(hs.y));
      float rpx = rho * 0.5 * viewHeight * gbufferProjection[1][1] / max(-vd.z, 0.3);
      vec3 veil = uw_scatter();
      for (int i = 0; i < 8; i++) {
        float a = float(i) * 2.3999632 + float(frameCounter % 64) * 0.9;
        vec2 off = sqrt((float(i) + 0.5) * 0.125) * rpx * vec2(cos(a), sin(a));
        ivec2 q = clamp(ivec2(s * res + off), ivec2(0), ivec2(res) - 1);
        float dq = texelFetch(depthtex0, q, 0).r;
        if (dq >= 1.0) {
          acc += veil;
          dsum += 64.0;
          wsum += 1.0;
        } else {
          vec3 vp = view_pos_from_depth((vec2(q) + 0.5) / res, dq);
          if (length(vp) > 1.2) {
            acc += min(texelFetch(colortex0, q, 0).rgb, vec3(64.0));
            dsum += clamp(-view_to_world_rel(vp).y, 0.0, 64.0);
            wsum += 1.0;
          }
        }
      }
    }
  }
  if (wsum > 0.0) {
    vec3 c = acc / wsum;
    float dy = dsum / wsum;
    float fill = smoothstep(0.0, 0.1, h.a);
    h.rgb = mix(c, h.rgb, fill);
    hd = mix(dy, hd, fill);
    float k = edge * (wsum * 0.125) * max(mix(0.2, 0.6, smoothstep(0.02, 0.3, spd)), (1.0 - h.a) * UW_FILL_RATE);
    out_col = vec4(hdr_safe(mix(h.rgb, c, k)), saturate(mix(h.a, 1.0, k)));
    out_depth = vec4(mix(hd, dy, k), 0.0, 0.0, 0.0);
  } else {
    out_col = vec4(hdr_safe(h.rgb), saturate(h.a));
    out_depth = vec4(hd, 0.0, 0.0, 0.0);
  }
#else
  out_col = vec4(0.0);
  out_depth = vec4(0.0);
#endif
}

#endif

#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/post/taa.glsl"
#include "/include/math.glsl"
#include "/include/color.glsl"

#ifndef GBUF_FLAGS
#define GBUF_FLAGS 0
#endif

#ifdef STAGE_VERTEX

in vec3 vaPosition;
in vec4 vaColor;
in vec2 vaUV0;
in ivec2 vaUV2;
in vec3 vaNormal;

out vec2 v_uv;
out vec2 v_lm;
out vec4 v_color;
out vec3 v_normal;
out vec3 v_rel;
#ifdef TRANS_REFLECT
// Must match the water entry in block.properties.
#define WATER_BLOCK_ID 100
in vec4 mc_Entity;
out float v_water;
#endif

void main() {
  vec3 pos = vaPosition + chunkOffset;
  vec4 view_pos = modelViewMatrix * vec4(pos, 1.0);
  gl_Position = projectionMatrix * view_pos;
#if !(GBUF_FLAGS & 2)
  gl_Position.xy += taa_jitter_ndc() * gl_Position.w;
#endif
  v_uv = vaUV0;
  v_lm = clamp(vec2(vaUV2) / 240.0, 0.0, 1.0);
  v_color = vaColor;
  v_normal = mat3(gbufferModelViewInverse) * (normalMatrix * vaNormal);
  v_rel = (gbufferModelViewInverse * view_pos).xyz;
#ifdef TRANS_REFLECT
  v_water = abs(mc_Entity.x - float(WATER_BLOCK_ID)) < 0.5 ? 1.0 : 0.0;
#endif
}

#else

#if !TAA_ENABLED
#define frameCounter 0
#endif
#include "/include/lighting/surface.glsl"
#include "/include/sky/fog.glsl"
#include "/include/entity.glsl"
#ifdef GBUF_ENTITY_ID
uniform int entityId;
#endif
#ifdef TRANS_REFLECT
#include "/include/space.glsl"
#include "/include/water.glsl"
#include "/include/water_view.glsl"
uniform sampler2D depthtex1;
#endif

uniform sampler2D gtexture;

in vec2 v_uv;
in vec2 v_lm;
in vec4 v_color;
in vec3 v_normal;
in vec3 v_rel;
#ifdef TRANS_REFLECT
in float v_water;
#endif

layout(location = 0) out vec4 out_c3;
#ifdef TRANS_TINT
// Multiplied into the opaque scene (blend DST_COLOR, ZERO): the filter of stained glass, ice and slime.
layout(location = 1) out vec4 out_c0;
#endif
#ifdef TRANS_SLOPE
// Wave slope of water, replaced where alpha is 1 (read by the composite blend pass for refraction).
layout(location = 2) out vec4 out_slope;
#endif

void main() {
#ifdef TRANS_TINT
  out_c0 = vec4(1.0);
#endif
#ifdef TRANS_SLOPE
  out_slope = vec4(0.0);
#endif
  vec4 col = texture(gtexture, v_uv) * v_color;
  if (col.a < 0.004) {
    discard;
  }
  vec3 n = dot(v_normal, v_normal) > 0.01 ? normalize(v_normal) : vec3(0.0, 1.0, 0.0);
  float dist = length(v_rel);
  vec3 dir = v_rel / max(dist, 0.0001);
#ifdef GBUF_BEAM
  vec3 beam = fog_apply(srgb_to_linear(col.rgb) * 3.0, v_rel, dir);
  out_c3 = vec4(hdr_safe(beam * col.a), col.a);
  return;
#endif
#ifdef GBUF_ENTITY
  col.rgb = mix(col.rgb, entityColor.rgb, entityColor.a);
#endif
  int lit_flags = 0;
#ifdef GBUF_ENTITY_ID
  lit_flags |= entity_emissive_flags(entityId, col.rgb);
#endif
#if defined TRANS_REFLECT
  if (v_water > 0.5 && isEyeInWater == 1) {
    if (abs(n.y) < 0.9 || dir.y < 0.0) {
      discard;
    }
    vec2 sl_u = vec2(0.0);
#if WATER_QUALITY >= 1
    float wave_u = far_fade(dist, 80.0, 260.0);
    if (wave_u > 0.001) {
      sl_u = water_slope(v_rel.xz + cameraPosition.xz, frameTimeCounter, water_footprint(dist, dir.y)) * wave_u;
    }
#endif
    out_c3 = uw_surface_below(dir, normalize(vec3(-sl_u.x, 1.0, -sl_u.y)), v_lm.y);
    return;
  }
#endif
#if defined TRANS_REFLECT && WATER_QUALITY >= 1
  if (v_water > 0.5 && isEyeInWater == 0) {
    vec3 nw = n;
    vec2 sl = vec2(0.0);
    float wave_d = far_fade(dist, 80.0, 260.0);
    float wave = water_wave_fade(dist, dir.y);
    float fp = water_footprint(dist, dir.y);
    if (n.y > 0.9) {
      vec2 wxz = v_rel.xz + cameraPosition.xz;
      if (wave > 0.001) {
        sl = water_slope(wxz, frameTimeCounter, fp) * wave;
      }
      sl += water_ripple_slope(wxz, dist, fp);
      sl /= max(1.0, length(sl) / 0.9);
      nw = normalize(vec3(-sl.x, 1.0, -sl.y));
    }
    float thick = 64.0;
    float behind = texelFetch(depthtex1, ivec2(gl_FragCoord.xy), 0).r;
    if (behind < 1.0) {
      vec3 vp = view_pos_from_depth(gl_FragCoord.xy / vec2(viewWidth, viewHeight), behind);
      thick = clamp(length(vp) - dist, 0.0, 64.0);
    }
    float a;
    float sky_w;
    vec3 c = water_shade(nw, n, v_rel, dir, thick, smoothstep(0.0, 0.4, thick), v_color.rgb, v_lm, 0,
                         0.2 * max(1.0 - wave_d, water_detail_loss(fp)), a, sky_w);
#ifdef TRANS_SLOPE
    out_slope = vec4(clamp(0.5 + sl, vec2(0.02), vec2(0.98)), sky_w, (WATER_REFRACTION > 0.0 || REFLECTIONS > 0) ? 1.0 : 0.0);
#endif
    c = fog_apply(c, v_rel, dir);
    out_c3 = vec4(hdr_safe(c * a), a);
    return;
  }
#endif
  vec3 lit = light_surface(srgb_to_linear(col.rgb), n, v_lm, 1.0, lit_flags, v_rel);
  float alpha = col.a;
#ifdef TRANS_TINT
  out_c0 = vec4(mix(vec3(1.0), srgb_to_linear(col.rgb), col.a), 1.0);
  alpha = col.a * col.a;
#endif
#if defined TRANS_REFLECT
  if (isEyeInWater == 0) {
    float fres = 0.02 + 0.98 * pow(1.0 - saturate(dot(n, -dir)), 5.0);
    vec3 refl = sky_radiance(reflect(dir, n)) * (0.15 + 0.85 * v_lm.y);
    lit = mix(lit, refl, fres);
    alpha = mix(alpha, 1.0, fres);
  }
#endif
  lit = fog_apply(lit, v_rel, dir);
  out_c3 = vec4(hdr_safe(lit * alpha), alpha);
}

#endif

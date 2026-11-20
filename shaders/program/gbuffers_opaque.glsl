#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/post/taa.glsl"
#include "/include/math.glsl"
#include "/include/gbuffer.glsl"
#include "/include/entity.glsl"
#if defined(GBUF_TERRAIN) && LITEMATICA_FIX && defined(STAGE_FRAGMENT)
#include "/include/atlas_nearest.glsl"
#endif
#if defined(GBUF_TERRAIN) && EMITTER_GLOW > 0
#define GBUF_EMITTER 1
#include "/include/emitter.glsl"
#endif
#if defined(GBUF_TERRAIN) && (EMITTER_GLOW > 0 || AO_QUALITY > 0 || FOLIAGE_WAVING > 0)
#define GBUF_MC_ID 1
#endif
#if defined(GBUF_TERRAIN) && FOLIAGE_WAVING > 0
#define GBUF_WAVING 1
#endif

#ifndef GBUF_FLAGS
#define GBUF_FLAGS 0
#endif

#if COMPAT_LABPBR && !defined(GBUF_NOTEX) && !(GBUF_FLAGS & 4) && (defined(GBUF_TERRAIN) || defined(GBUF_ENTITY) || defined(GBUF_BLOCK_ID) || (GBUF_FLAGS & 2))
#define GBUF_LABPBR 1
#endif
#include "/include/compat/labpbr.glsl"

#if defined(GBUF_LABPBR) || defined(GBUF_HAND_LIT) || defined(GBUF_ENTITY)
#define GBUF_NEED_REL 1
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
#ifdef GBUF_NEED_REL
out vec3 v_rel;
#endif
#ifdef GBUF_MC_ID
in vec4 mc_Entity;
flat out float v_emit_id;
#endif
#ifdef GBUF_WAVING
in vec4 mc_midTexCoord;
#include "/include/foliage_wind.glsl"
#endif

void main() {
#ifdef GBUF_MC_ID
  v_emit_id = mc_Entity.x;
#endif
  vec3 pos = vaPosition + chunkOffset;
#ifdef GBUF_WAVING
  pos += foliage_wind(pos, mc_Entity.x, vaUV0.y < mc_midTexCoord.y ? 1.0 : 0.0, vaNormal);
#endif
  vec4 view_pos = modelViewMatrix * vec4(pos, 1.0);
  gl_Position = projectionMatrix * view_pos;
#if !(GBUF_FLAGS & 2)
  gl_Position.xy += taa_jitter_ndc() * gl_Position.w;
#endif
#if (GBUF_FLAGS & 4)
  // Eye layers sit on the body surface and are drawn by another program, so the depth test must not depend on
  // bit identical depth between the two.
#if EYES_FIX == 1
  gl_Position.z -= gl_Position.w * 1.0e-4;
#elif EYES_FIX == 3
  gl_Position.z += gl_Position.w * 1.0e-4;
#else
  gl_Position.z -= gl_Position.w * 1.0e-5;
#endif
#endif
  v_uv = vaUV0;
  v_lm = clamp(vec2(vaUV2) / 240.0, 0.0, 1.0);
  v_color = vaColor;
  v_normal = mat3(gbufferModelViewInverse) * (normalMatrix * vaNormal);
#ifdef GBUF_NEED_REL
  v_rel = (gbufferModelViewInverse * view_pos).xyz;
#endif
}

#else

#ifdef GBUF_HAND_LIT
#if !TAA_ENABLED
#define frameCounter 0
#endif
#include "/include/color.glsl"
#include "/include/lighting/surface.glsl"
#include "/include/sky/fog.glsl"
#endif

#if HAND_DEBUG >= 6
// Program probe colours: hand magenta, eye layer cyan, other entity green, textured blue, textured_lit red, basic white.
#if defined(GBUF_HAND_LIT)
#define PROBE_RGB vec3(1.0, 0.0, 1.0)
#elif defined(GBUF_ENTITY) && (GBUF_FLAGS & 4)
#define PROBE_RGB vec3(0.0, 1.0, 1.0)
#elif defined(GBUF_ENTITY)
#define PROBE_RGB vec3(0.0, 1.0, 0.0)
#elif defined(GBUF_PROBE) && GBUF_PROBE == 1
#define PROBE_RGB vec3(0.0, 0.0, 1.0)
#elif defined(GBUF_PROBE) && GBUF_PROBE == 2
#define PROBE_RGB vec3(1.0, 0.0, 0.0)
#elif defined(GBUF_NOTEX)
#define PROBE_RGB vec3(1.0)
#endif
#endif
#if (HAND_DEBUG > 0 && HAND_DEBUG < 6 && (defined(GBUF_HAND_LIT) || defined(GBUF_ENTITY))) || (HAND_DEBUG >= 6 && defined(PROBE_RGB))
#define HAND_DBG_ON 1
#endif

uniform sampler2D gtexture;
#if defined(GBUF_ENTITY) && (GBUF_FLAGS & 4) && EYES_ARM > 0
#define EYES_ARM_ON 1
#endif
#if defined(GBUF_ENTITY) && (GBUF_FLAGS & 4) && EYES_ARM == 0 && EYES_GLOW == 1
#define EYES_GLOW_ON 1
#endif

#ifdef GBUF_LABPBR
uniform sampler2D normals;
uniform sampler2D specular;
#endif
#ifdef GBUF_ENTITY_ID
uniform int entityId;
#endif
#ifdef GBUF_BLOCK_ID
uniform int blockEntityId;
#endif

in vec2 v_uv;
in vec2 v_lm;
in vec4 v_color;
in vec3 v_normal;
#ifdef GBUF_NEED_REL
in vec3 v_rel;
#endif
#ifdef GBUF_MC_ID
flat in float v_emit_id;
#endif

#if defined(GBUF_BASIC) && LITEMATICA_FIX
#include "/include/color.glsl"
// Overlay boxes and lines (Litematica, malilib, block outline) are drawn as forward, unlit colour with the vertex alpha.
// Alpha is doubled and clamped because the vertex alpha of vanilla style overlays is low for the HDR scene.
layout(location = 0) out vec4 out_c3;

void main() {
  float a = clamp(v_color.a * 2.0, 0.0, 1.0);
  if (a < 0.004) {
    discard;
  }
  out_c3 = vec4(hdr_safe(srgb_to_linear(v_color.rgb) * a), a);
}
#else
#ifdef GBUF_HAND_LIT
// The hand is lit here and also written to colortex3 with alpha 1. colortex11 gets the hand mask in alpha, so the
// composite pass skips the water layer under it. colortex1 and colortex2 also get the real gbuffer data, so
// a deferred pass that runs after the hand (pass order is not measured) lights the hand instead of blanking it.
layout(location = 0) out vec4 out_c0;
layout(location = 1) out vec4 out_c1;
layout(location = 2) out vec4 out_c2;
layout(location = 3) out vec4 out_c3;
layout(location = 4) out vec4 out_c11;
#elif defined(GBUF_ENTITY_CLEAR_WATER)
layout(location = 0) out vec4 out_c1;
layout(location = 1) out vec4 out_c2;
layout(location = 2) out vec4 out_c3;
layout(location = 3) out vec4 out_c11;
#else
layout(location = 0) out vec4 out_c1;
layout(location = 1) out vec4 out_c2;
#if (defined(EYES_ARM_ON) && EYES_ARM == 2) || defined(EYES_GLOW_ON)
layout(location = 2) out vec4 out_c3;
#endif
#endif

void main() {
#ifdef GBUF_NOTEX
  vec4 tex = vec4(1.0);
#elif defined(GBUF_TERRAIN) && LITEMATICA_FIX
  vec4 tex = atlas_sample_nearest(gtexture, v_uv);
#else
  vec4 tex = texture(gtexture, v_uv);
#endif
#ifdef GBUF_LABPBR
  mat3 tbn = labpbr_tbn(safe_normalize(v_normal, vec3(0.0, 1.0, 0.0)), v_rel, v_uv);
  vec4 nt = texture(normals, v_uv);
  vec4 st = texture(specular, v_uv);
#endif
  vec3 tex_rgb = tex.rgb;
#if !defined(GBUF_NOTEX) && !(GBUF_FLAGS & 4)
  if (TEXTURE_SOFTNESS > 0.0) {
    // Two extra mips on a 16 px tile leave a 4 px wide footprint, so the sample stays inside one block texture.
    // Footprints that touch transparent texels (leaves, grass) use one mip only, so the leaf shape survives.
    vec2 texel_uv = v_uv * vec2(textureSize(gtexture, 0));
    float lod = 0.5 * log2(max(max(dot(dFdx(texel_uv), dFdx(texel_uv)), dot(dFdy(texel_uv), dFdy(texel_uv))), 1.0));
    vec4 soft = textureLod(gtexture, v_uv, lod + 2.0);
    if (soft.a < 0.999) {
      soft = textureLod(gtexture, v_uv, lod + 1.0);
    }
    float gate = mix(1.0, 0.5, smoothstep(0.7, 0.95, luma(tex.rgb))) * smoothstep(0.9, 1.0, soft.a);
    tex_rgb = mix(tex.rgb, soft.rgb, TEXTURE_SOFTNESS * gate);
  }
#endif
  float alpha = tex.a;
  float ao = 1.0;
#ifdef GBUF_TERRAIN
  ao = v_color.a;
#elif EYES_FIX == 2 && (GBUF_FLAGS & 4)
#else
  alpha *= v_color.a;
#endif
#if GOLEM_EYE_PROBE && defined(GBUF_ENTITY) && (GBUF_FLAGS & 4)
  tex_rgb = vec3(1.0, 0.0, 1.0);
  alpha = 1.0;
#endif
#if HAND_DEBUG == 7 && defined(PROBE_RGB)
  alpha = 1.0;
#endif
#if !(defined(EYES_ARM_ON) && (EYES_ARM == 1 || EYES_ARM == 2 || EYES_ARM == 3))
  if (alpha < 0.1) {
    discard;
  }
#endif
#if defined(GBUF_HAND_LIT) && HAND_OPAQUE_FIX
  // Translucent items are left to the hand_water program, which uses the texture alpha.
  if (tex.a < 0.99) {
    discard;
  }
#endif
#if (GBUF_FLAGS & 4) && !(GOLEM_EYE_PROBE && defined(GBUF_ENTITY)) && !(defined(EYES_ARM_ON) && (EYES_ARM == 1 || EYES_ARM == 2 || EYES_ARM == 3))
  // Eye layers are additive in vanilla: black texels add nothing and must not replace the body.
  if (max(tex.r, max(tex.g, tex.b)) < 0.03) {
    discard;
  }
#endif
#if GOLEM_EYE_PROBE && defined(GBUF_ENTITY) && (GBUF_FLAGS & 4)
  vec3 albedo = tex_rgb;
#elif EYES_FIX == 2 && (GBUF_FLAGS & 4)
  vec3 albedo = tex_rgb;
#else
  vec3 albedo = tex_rgb * v_color.rgb;
#endif
  vec3 n = v_normal;
  int material = 0;
  int flags = GBUF_FLAGS;
#ifdef GBUF_ENTITY_ID
  flags |= entity_emissive_flags(entityId, tex.rgb);
#endif
#ifdef GBUF_BLOCK_ID
  flags |= block_entity_emissive_flags(blockEntityId, tex.rgb);
#endif
#ifdef GBUF_LABPBR
  n = safe_normalize(v_normal, vec3(0.0, 1.0, 0.0));
  labpbr_apply(nt, st, tbn, n, albedo, material, flags);
#endif
#ifdef GBUF_EMITTER
  if ((flags & GB_FLAG_EMISSIVE) == 0) {
    flags |= block_emitter_flags(int(v_emit_id + 0.5), tex.rgb);
  }
#endif
#if defined(GBUF_MC_ID) && AO_QUALITY > 0
  int emit_id = int(v_emit_id + 0.5);
  if (emit_id >= BLOCK_ID_FOLIAGE_MIN && emit_id <= BLOCK_ID_FOLIAGE_MAX) {
    flags |= GB_FLAG_FOLIAGE;
  }
#endif
#ifdef GBUF_ENTITY
  albedo = mix(albedo, entityColor.rgb, entityColor.a);
#endif
#ifdef HAND_DBG_ON
  // Diagnostic output, see docs/DECISION_LOG.md L140 and L143. Entities pass through the deferred lighting and the grade,
  // the hand only through the grade.
#ifdef PROBE_RGB
  vec3 dbg = PROBE_RGB;
#else
  vec3 dbg = vec3(1.0, 0.0, 1.0);
#endif
#if HAND_DEBUG == 2
  dbg = tex.rgb;
#elif HAND_DEBUG == 3
  dbg = fract(gl_FragCoord.y / 32.0) < 0.5 ? v_color.rgb : vec3(v_lm, 0.0);
#elif HAND_DEBUG == 4 && defined(GBUF_ENTITY)
  dbg = albedo;
#elif HAND_DEBUG == 5
  dbg = n * 0.5 + 0.5;
#endif
#endif
#ifdef GBUF_HAND_LIT
  vec3 nl = safe_normalize(n, vec3(0.0, 1.0, 0.0));
  // The hand sits inside the player body that the shadow map contains, so it uses the sky light fallback instead of the
  // shadow lookup. Its light is the player's own light at the eye, and rel is the camera: the hand space position that
  // the vertex shader sees is not a world position the shadow, cloud and light volume lookups can use.
  vec2 hand_lm = max(v_lm, vec2(eyeBrightnessSmooth) / 240.0);
  vec3 lit = light_surface(srgb_to_linear(albedo), nl, hand_lm, 1.0, flags | GB_FLAG_NO_SHADOW, vec3(0.0));
  lit = fog_apply(lit, vec3(0.0), safe_normalize(v_rel, vec3(0.0, 0.0, -1.0)));
#if HAND_DEBUG == 4
  dbg = (any(isnan(lit)) || any(isinf(lit))) ? vec3(0.0, 1.0, 0.0) : (any(lessThan(lit, vec3(0.0))) ? vec3(0.0, 0.0, 1.0) : lit);
#endif
  if (any(isnan(lit)) || any(isinf(lit))) {
    lit = srgb_to_linear(albedo) * (0.3 + 0.7 * hand_lm.y);
  }
  vec4 c1;
  vec4 c2;
#ifdef HAND_DBG_ON
  encode_gbuffer(n, hand_lm, dbg, 1.0, 0, flags | GB_FLAG_EMISSIVE, c1, c2);
  out_c0 = vec4(HAND_DEBUG == 4 ? dbg : srgb_to_linear(dbg), 1.0);
#else
  encode_gbuffer(n, hand_lm, albedo, 1.0, 0, flags, c1, c2);
  out_c0 = vec4(hdr_safe(lit), 1.0);
#endif
  out_c1 = c1;
  out_c2 = c2;
#if HAND_OPAQUE_FIX
  out_c3 = vec4(hdr_safe(lit), 1.0);
  out_c11 = vec4(0.0, 0.0, 0.0, 1.0);
#else
  out_c3 = vec4(0.0);
  out_c11 = vec4(0.0);
#endif
#else
  vec4 c1;
  vec4 c2;
  vec2 lm = v_lm;
#ifdef GBUF_ENTITY
  lm = entity_light_fallback(lm, length(v_rel));
#if defined(EYES_ARM_ON) && EYES_ARM == 3
  lm = vec2(1.0);
#endif
#if EYES_FIX == 2 && (GBUF_FLAGS & 4)
  // colortex1 alpha holds sky light; a zero value can fail the alpha test Iris adds on the first draw buffer.
  lm.y = max(lm.y, 1.0 / 63.0);
#endif
#endif
#ifdef HAND_DBG_ON
  albedo = dbg;
  flags |= GB_FLAG_EMISSIVE;
#endif
#if defined(EYES_ARM_ON) && (EYES_ARM == 1 || EYES_ARM == 2)
  albedo = vec3(1.0, 0.85, 0.4);
  flags |= GB_FLAG_EMISSIVE;
#endif
  encode_gbuffer(n, lm, albedo, ao, material, flags, c1, c2);
  out_c1 = c1;
  out_c2 = c2;
#if defined(EYES_ARM_ON) && EYES_ARM == 2
  out_c3 = vec4(2.0, 1.7, 0.8, 0.0);
#endif
#ifdef EYES_GLOW_ON
  out_c3 = vec4(albedo * EYES_GLOW_GAIN, 0.0);
#endif
#if defined(EYES_ARM_ON) && EYES_ARM == 4
  gl_FragDepth = 0.0;
#endif
#ifdef GBUF_ENTITY_CLEAR_WATER
  out_c3 = vec4(0.0);
  out_c11 = vec4(0.0);
#endif
#endif
}
#endif

#endif

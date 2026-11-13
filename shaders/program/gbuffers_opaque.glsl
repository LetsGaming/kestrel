#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/post/taa.glsl"
#include "/include/math.glsl"
#include "/include/gbuffer.glsl"
#include "/include/entity.glsl"

#ifndef GBUF_FLAGS
#define GBUF_FLAGS 0
#endif

#if COMPAT_LABPBR && !defined(GBUF_NOTEX) && !(GBUF_FLAGS & 4) && (defined(GBUF_TERRAIN) || defined(GBUF_ENTITY) || defined(GBUF_BLOCK_ID) || (GBUF_FLAGS & 2))
#define GBUF_LABPBR 1
#endif
#include "/include/compat/labpbr.glsl"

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
#ifdef GBUF_LABPBR
out vec3 v_rel;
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
#ifdef GBUF_LABPBR
  v_rel = (gbufferModelViewInverse * view_pos).xyz;
#endif
}

#else

uniform sampler2D gtexture;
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
#ifdef GBUF_LABPBR
in vec3 v_rel;
#endif

layout(location = 0) out vec4 out_c1;
layout(location = 1) out vec4 out_c2;

void main() {
#ifdef GBUF_NOTEX
  vec4 tex = vec4(1.0);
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
#else
  alpha *= v_color.a;
#endif
  if (alpha < 0.1) {
    discard;
  }
  vec3 albedo = tex_rgb * v_color.rgb;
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
#ifdef GBUF_ENTITY
  albedo = mix(albedo, entityColor.rgb, entityColor.a);
#endif
  vec4 c1;
  vec4 c2;
  encode_gbuffer(n, v_lm, albedo, ao, material, flags, c1, c2);
  out_c1 = c1;
  out_c2 = c2;
}

#endif

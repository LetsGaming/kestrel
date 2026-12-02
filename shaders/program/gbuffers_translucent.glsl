#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/post/taa.glsl"
#include "/include/math.glsl"
#include "/include/block_ids.glsl"
#include "/include/color.glsl"
#include "/include/water/packed.glsl"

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
flat out float v_proj_diff;
#ifdef TRANS_REFLECT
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
  v_proj_diff = abs(projectionMatrix[2][2] - gbufferProjection[2][2]);
#ifdef TRANS_REFLECT
  v_water = abs(mc_Entity.x - float(BLOCK_ID_WATER)) < 0.5 ? 1.0 : 0.0;
#endif
}

#else

#include "/include/lighting/surface.glsl"
#include "/include/sky/fog.glsl"
#include "/include/entity.glsl"
#ifdef GBUF_ENTITY_ID
uniform int entityId;
#endif
#ifdef TRANS_REFLECT
#include "/include/space.glsl"
#include "/include/water/surface.glsl"
uniform sampler2D depthtex1;
#endif

uniform sampler2D gtexture;
#if defined(TRANS_REFLECT) && LITEMATICA_FIX
#include "/include/atlas_nearest.glsl"
#endif

in vec2 v_uv;
in vec2 v_lm;
in vec4 v_color;
in vec3 v_normal;
in vec3 v_rel;
flat in float v_proj_diff;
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
#if defined(GBUF_HAND_CLEAR) && DIMENSION == 0
// rgb is cleared and alpha is raised to 1 where the hand mask is set (blend SRC_ALPHA, ONE_MINUS_SRC_ALPHA, ONE, ONE); a zero alpha keeps the old value.
layout(location = 1) out vec4 out_c11;
#endif

void main() {
#if defined(GBUF_HAND_CLEAR) && DIMENSION == 0
  out_c11 = vec4(0.0);
#endif
#ifdef TRANS_TINT
  out_c0 = vec4(1.0);
#endif
#ifdef TRANS_SLOPE
  // Glass and ice share this program. Their alpha 1 replaces the water marker, so water behind a pane gets no water pass.
  out_slope = vec4(0.0, 0.0, 0.0, 1.0);
#endif
#if defined(TRANS_REFLECT) && LITEMATICA_FIX
  vec4 tex4 = atlas_sample_nearest(gtexture, v_uv);
#else
  vec4 tex4 = texture(gtexture, v_uv);
#endif
  vec4 col = tex4 * v_color;
  if (col.a < 0.004) {
    discard;
  }
  vec3 n = dot(v_normal, v_normal) > 0.01 ? normalize(v_normal) : vec3(0.0, 1.0, 0.0);
  float dist = length(v_rel);
  vec3 dir = v_rel / max(dist, 0.0001);
  // The first person arm is drawn by the translucent entity program. Only the hand projection tells it apart: a mob can be
  // as close to the camera as the arm.
  bool fp_hand = false;
#if (GBUF_FLAGS & 2)
  fp_hand = true;
#elif defined(GBUF_ENTITY)
  fp_hand = v_proj_diff > 1.0e-4;
#endif
#ifdef GBUF_BEAM
  vec3 beam = fog_apply(srgb_to_linear(col.rgb) * 3.0, v_rel, dir);
  out_c3 = vec4(hdr_safe(beam * col.a), col.a);
  return;
#endif
#ifdef GBUF_ENTITY
  if (fp_hand) {
    // The first person arm has no damage tint, and the entityColor and vertex colour values it sees are not known to be
    // neutral: use the plain skin texture.
    col.rgb = tex4.rgb;
  } else {
    col.rgb = mix(col.rgb, entityColor.rgb, entityColor.a);
  }
#endif
  int lit_flags = 0;
  if (fp_hand) {
    lit_flags |= GB_FLAG_HAND;
  }
#ifdef GBUF_ENTITY
  lit_flags |= GB_FLAG_ENTITY;
#endif
#ifdef GBUF_ENTITY_ID
  lit_flags |= entity_emissive_flags(entityId, col.rgb);
#endif
#if defined TRANS_REFLECT
  if (v_water > 0.5 && isEyeInWater == 1) {
    if (abs(n.y) < 0.9 || dir.y < 0.0) {
      discard;
    }
    // The layer is clear from below: composite draws the surface.
    out_c3 = vec4(0.0);
    return;
  }
#endif
#if defined TRANS_REFLECT && WATER_QUALITY >= 1
  if (v_water > 0.5 && isEyeInWater == 0) {
    vec3 nw = n;
    vec2 sl = vec2(0.0);
    float wave = water_wave_fade(dist, dir.y);
    float fp = water_footprint(dist, dir.y);
    float far_lost = 0.0;
    if (n.y > 0.9) {
      vec2 wxz = v_rel.xz + cameraPosition.xz;
      if (wave > 0.001) {
        sl = water_slope(wxz, frameTimeCounter, fp, dist) * wave;
      }
#if WATER_FAR_TEXTURE
      float stat_k = water_static_fade(dist, dir.y);
      if (stat_k > 0.001) {
        // Only the lost energy is used, so the glint roughness stays as with the swell and the noise is dropped by the compiler.
        water_static_slope(wxz, fp, far_lost);
        far_lost *= stat_k;
      }
#endif
      sl += water_ripple_slope(wxz, dist, fp);
      sl /= max(1.0, length(sl) / 0.9);
      nw = normalize(vec3(-sl.x, 1.0, -sl.y));
    }
    float a;
    float sky_w;
    // Toward the LOD range the body model of the LOD water takes over (see voxy_translucent.glsl) so no border shows.
    // The loaded chunks end near far: over the last 48 to 20 blocks the chunk water takes the LOD water model, so nothing
    // changes where the Voxy water begins.
    water_edge_k = smoothstep(far - 48.0, far - 20.0, dist);
    float lod_k = water_lod_k_eff(dist);
    // At weight 1 the thickness of the LOD model replaces the measured one, so the depth behind is not read.
    float thick = 64.0;
    if (lod_k < 1.0) {
      float behind = texelFetch(depthtex1, ivec2(gl_FragCoord.xy), 0).r;
      if (behind < 1.0) {
        vec3 vp = view_pos_from_depth(gl_FragCoord.xy / vec2(viewWidth, viewHeight), behind);
        thick = clamp(length(vp) - dist, 0.0, 64.0);
      }
    }
    thick = mix(thick, water_lod_thick(dir, v_rel.xz + cameraPosition.xz), lod_k);
    float shore_k = mix(smoothstep(0.0, 0.4, thick), 1.0, lod_k);
    vec2 w_lm = v_lm;
    int w_flags = 0;
    // The LOD water takes sky light 1.0 and the LOD light model; the chunk water joins it over the same range.
    w_lm.y = mix(v_lm.y, 1.0, lod_k);
    // The LOD light model has no shadow map, so it starts only where the map has ended. Sooner it draws a ring.
    if (lod_k > 0.999 && dist >= float(SHADOW_DISTANCE)) {
      w_flags = GB_FLAG_LOD;
    }
    vec3 c = water_shade(nw, n, v_rel, dir, thick, shore_k, v_color.rgb, w_lm, w_flags,
                         water_rough_floor(dist, dir.y) + 2.0 * far_lost, a, sky_w);
    c = water_far_grade(c, lod_k);
#ifdef TRANS_SLOPE
    // The reflection pass reads a slope of a horizontal surface, so vertical faces such as waterfalls clear the marker.
    out_slope = n.y > 0.9 ? water_pack(sl, sky_w) : vec4(0.0, 0.0, 0.0, 1.0);
#endif
    c = fog_apply(c, v_rel, dir);
    out_c3 = vec4(hdr_safe(c * a), a);
    return;
  }
#endif
  vec2 lit_lm = v_lm;
#ifdef GBUF_ENTITY
  lit_lm = entity_light_fallback(v_lm, dist);
#endif
  vec3 lit_rel = v_rel;
  if (fp_hand) {
    // The hand space position is not a world position the shadow, cloud and light volume lookups can use.
    lit_rel = vec3(0.0);
    lit_flags |= GB_FLAG_NO_SHADOW;
    lit_lm = max(v_lm, vec2(eyeBrightnessSmooth) / 240.0);
  }
  vec3 lit = light_surface(srgb_to_linear(col.rgb), n, lit_lm, 1.0, lit_flags, lit_rel);
  if (fp_hand && (any(isnan(lit)) || any(isinf(lit)))) {
    lit = srgb_to_linear(col.rgb) * (0.3 + 0.7 * lit_lm.y);
  }
  float alpha = col.a;
#if (GBUF_FLAGS & 2)
  // Held items keep their texture alpha, so glass stays translucent.
#else
  if (fp_hand) {
    alpha = 1.0;
  }
#endif
#ifdef TRANS_TINT
  out_c0 = vec4(mix(vec3(1.0), srgb_to_linear(col.rgb), col.a), 1.0);
  alpha = col.a * col.a;
#endif
#if defined TRANS_REFLECT && GLASS_REFLECTIONS
  if (isEyeInWater == 0 && !(WATER_QUALITY == 0 && v_water > 0.5)) {
    float fres = 0.02 + 0.98 * pow(1.0 - saturate(dot(n, -dir)), 5.0);
    vec3 refl = sky_radiance(reflect(dir, n)) * (0.15 + 0.85 * v_lm.y);
    lit = mix(lit, refl, fres);
    alpha = mix(alpha, 1.0, fres);
  }
#endif
#if defined TRANS_REFLECT && WATER_QUALITY == 0
  if (v_water > 0.5 && isEyeInWater == 0) {
#ifdef TRANS_TINT
    out_c0 = vec4(1.0);
#endif
    alpha = col.a;
    lit = water_simple(lit, n, dir, v_lm.y, alpha);
  }
#endif
  lit = fog_apply(lit, fp_hand ? vec3(0.0) : v_rel, dir);
  if (fp_hand) {
    if (any(isnan(lit)) || any(isinf(lit))) {
      lit = srgb_to_linear(col.rgb) * (0.3 + 0.7 * lit_lm.y);
    }
    lit = max(lit, vec3(0.0));
  }
  out_c3 = vec4(hdr_safe(lit * alpha), alpha);
#if defined(GBUF_HAND_CLEAR) && DIMENSION == 0
  if (fp_hand) {
    out_c11 = vec4(0.0, 0.0, 0.0, alpha > 0.5 ? 1.0 : 0.0);
  }
#endif
}

#endif

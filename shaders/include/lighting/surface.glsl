#ifndef INCLUDE_SURFACE
#define INCLUDE_SURFACE 1

#include "/include/gbuffer.glsl"
#include "/include/lighting/ambient.glsl"
#include "/include/lighting/blocklight.glsl"
#include "/include/lighting/shadow.glsl"
#include "/include/lighting/caustics.glsl"
#include "/include/lighting/ao.glsl"
#include "/include/sky/clouds.glsl"
#ifdef SCREEN_SUN_ACTIVE
#include "/include/lighting/screen_sun.glsl"
#endif

#define SHADE_TINT_COLOR (vec3(0.88, 0.97, 1.14) / dot(vec3(0.88, 0.97, 1.14), vec3(0.2126, 0.7152, 0.0722)))
#define EMITTER_GAIN (EMITTER_GLOW == 2 ? 5.0 : 3.0)

// Shared by the deferred pass and every forward translucent program. albedo is linear.
// rel is the camera relative world position of the surface. sun_vis returns the shadow term of the direct light.
// ssao is the screen space occlusion (1 means none). It darkens sky ambient fully and block light by AO_BLOCK_WEIGHT (0 by default), never the sun.
vec3 light_surface(vec3 albedo, vec3 n_world, vec2 lm, float ao, int flags, vec3 rel, float ssao, out float sun_vis) {
  if ((flags & (GB_FLAG_ENTITY | GB_FLAG_HAND)) != 0) {
    // A model with no sky light would get no ambient at all and render pure black.
    lm.y = max(lm.y, 0.1);
  }
  vec3 l_dir = light_direction();
  float ndl = max(dot(n_world, l_dir), 0.0);
  bool leaf = false;
#if FOLIAGE_SSS
  leaf = (flags & (GB_FLAG_FOLIAGE | GB_FLAG_LOD)) == GB_FLAG_FOLIAGE;
  if (leaf) {
    ndl = saturate((dot(n_world, l_dir) + 0.5) / 1.5);
  }
#endif
  sun_vis = shadow_visibility(rel, n_world, l_dir, lm.y, flags);
  if (sun_vis > 0.02 && ndl > 0.02 && rainStrength < 1.0 && sun_dir_world().y > CS_SUN_A && (flags & GB_FLAG_NO_SHADOW) == 0) {
    sun_vis *= cloud_ground_shadow(rel);
  }
#ifdef SCREEN_SUN_ACTIVE
  if (sun_vis > 0.05 && ndl > 0.1 && (flags & GB_FLAG_HAND) == 0) {
    if ((flags & GB_FLAG_LOD) != 0) {
#if FAR_SHADE >= 2
      sun_vis *= far_sun_occlusion(n_world, l_dir);
#endif
    } else {
#if CONTACT_SHADOWS
      sun_vis *= contact_shadow(n_world, l_dir);
#endif
#if FAR_SHADE >= 2
      // Terrain between the end of the shadow map and the chunk render distance has no shadow lookup either.
      float fz = 1.0 - far_fade(length(rel), SHADOW_DIST_F * SHADOW_FADE_A, SHADOW_DIST_F * SHADOW_FADE_B);
      if (fz > 0.01) {
        sun_vis *= mix(1.0, far_sun_occlusion(n_world, l_dir), fz);
      }
#endif
    }
  }
#endif
  vec3 sky_amb = sky_ambient(n_world, lm.y);
  float side = 0.5 * pow(saturate(1.0 - ndl), 4.0);
#if DIMENSION == 1 && END_KEY_LIGHT == 2
  float wrap = dot(n_world, l_dir) * 0.5 + 0.5;
  vec3 direct = mix(light_color(), sky_amb, side) * (wrap * wrap * sun_vis);
  float rel_len2 = dot(rel, rel);
  if (rel_len2 > 0.0001) {
    float fres = 1.0 - saturate(dot(n_world, -rel * inversesqrt(rel_len2)));
    direct += vec3(0.55, 0.45, 0.95) * (0.18 * fres * fres * fres * ndl * ao_sky_term(ssao, ao, lm.y));
  }
#else
  vec3 direct = mix(light_color(), sky_amb, side) * (ndl * sun_vis);
#endif
#ifdef UW_CAUSTICS_ACTIVE
  if (isEyeInWater == 1) {
    direct *= uw_caustic_gain(cameraPosition.xz + rel.xz, lm.y);
  }
#endif
  vec3 amb = sky_amb * ao_sky_term(ssao, ao, lm.y);
#if DIMENSION == 1 && END_KEY_LIGHT == 2
  amb *= end_hemi_tint(n_world.y);
#endif
#if FOLIAGE_SSS
  if (leaf) {
    float glow = smoothstep(0.7, 1.0, dot(normalize(rel), l_dir));
    direct += light_color() * (0.45 * glow * sun_vis);
    float canopy = mix(0.82, 1.12, saturate(0.5 + 0.5 * n_world.y)) * mix(0.85, 1.0, smoothstep(0.6, 0.95, lm.y));
    amb *= canopy * 1.15;
  }
#endif
#if SHADOW_BOUNCE > 0 && DIMENSION == 0
  {
    float lit_k = saturate(ndl * sun_vis * 2.0);
    float sky_k = smoothstep(0.2, 0.95, lm.y);
    vec3 bounce = light_color() * (0.045 * (1.0 - lit_k) * (1.0 - 0.1 * n_world.y) * sky_k * sky_k * ao_sky_term(ssao, ao, lm.y));
    amb += bounce * ((1.0 - 0.8 * rainStrength) * day_factor());
  }
#endif
#if DIMENSION == -1 && NETHER_ATMOSPHERE >= 1
  amb = nether_ambient(amb, lm.x, n_world, cameraPosition.y + rel.y);
#endif
#if SHADE_TINT > 0 && DIMENSION == 0
  // Cool, luma neutral tint on ambient light where the sun does not reach, only under open sky and by day.
  float shaded = (1.0 - saturate(ndl * sun_vis * 2.0)) * day_factor() * (1.0 - rainStrength) * smoothstep(0.3, 0.9, lm.y);
  amb *= mix(vec3(1.0), SHADE_TINT_COLOR, shaded * (SHADE_TINT == 2 ? 1.0 : 0.6));
#endif
  vec3 blk = block_light(lm.x, n_world, rel, flags) * ao_block_term(ssao);
  vec3 lit = albedo * (direct + amb + blk);
#if DIMENSION == -1 && NETHER_ATMOSPHERE >= 1
  lit = max(lit, nether_floor_color());
#endif
  if ((flags & GB_FLAG_EMISSIVE) != 0) {
    lit += albedo;
#if DIMENSION == -1 && NETHER_ATMOSPHERE >= 1
    lit += albedo * albedo * 1.6;
#endif
#if EMITTER_GLOW > 0
    if ((flags & GB_FLAG_EMITTER) != 0) {
      lit += albedo * EMITTER_GAIN;
    }
#endif
  }
  return lit;
}

vec3 light_surface_vis(vec3 albedo, vec3 n_world, vec2 lm, float ao, int flags, vec3 rel, out float sun_vis) {
  return light_surface(albedo, n_world, lm, ao, flags, rel, 1.0, sun_vis);
}

vec3 light_surface(vec3 albedo, vec3 n_world, vec2 lm, float ao, int flags, vec3 rel, float ssao) {
  float sun_vis;
  return light_surface(albedo, n_world, lm, ao, flags, rel, ssao, sun_vis);
}

vec3 light_surface(vec3 albedo, vec3 n_world, vec2 lm, float ao, int flags, vec3 rel) {
  return light_surface(albedo, n_world, lm, ao, flags, rel, 1.0);
}

// Callers without a position (Voxy LOD pixels) get the sky light fallback instead of a shadow lookup.
vec3 light_surface(vec3 albedo, vec3 n_world, vec2 lm, float ao, int flags) {
  return light_surface(albedo, n_world, lm, ao, flags | GB_FLAG_LOD, vec3(0.0));
}

#endif

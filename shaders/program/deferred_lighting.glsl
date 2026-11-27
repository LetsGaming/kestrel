#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/color.glsl"
#include "/include/gbuffer.glsl"
#include "/include/space.glsl"
#include "/include/post/taa.glsl"
#include "/include/noise.glsl"
#if !TAA_ENABLED
#define frameCounter 0
#endif
#if DIMENSION == 0 && (CONTACT_SHADOWS || FAR_SHADE >= 2)
#define SCREEN_SUN_ACTIVE 1
#endif
#include "/include/lighting/surface.glsl"
#include "/include/lighting/wetness.glsl"
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds.glsl"
#if COMPAT_LABPBR
#define LABPBR_LIGHTING 1
#include "/include/compat/labpbr.glsl"
#endif

#ifdef CLOUD_BUFFERED
uniform sampler2D colortex9;

// Reads the reduced size cloud buffer by hand, so it does not depend on the sampler filter of colortex9. 3 by 3 taps,
// weighted by the distance to the pixel and by the difference between each tap transmittance and the bilinear
// transmittance, so thin bright edges stay put and do not bleed into clear sky. The texels are premultiplied.
#if CLOUD_DENOISE
// The accumulated buffer gets a 2 by 2 bilinear blend. The transmittance term only protects bright thin edges, and its
// floor keeps every tap in the blend so no dither pattern survives. No depth term is needed: the cloud color never
// depends on scene depth. Past about 250 blocks an extra ring of 8 taps widens with the cloud distance (t0 is the
// distance to the slab along dir), weighted by transmittance and luma against the bilinear value, so distant clouds are
// smooth even when the history weight is zero and near clouds stay sharp.
vec4 cloud_half_sample(vec2 uv, vec3 dir) {
  ivec2 hs = textureSize(colortex9, 0);
  vec2 texels = vec2(viewWidth, viewHeight) / CLOUD_BUF_DIV;
  ivec2 lo = ivec2(0);
  ivec2 hi = hs - 1;
  vec2 pf = uv * texels - 0.5;
  ivec2 b0 = ivec2(floor(pf));
  vec2 fb = pf - vec2(b0);
  vec4 t00 = texelFetch(colortex9, clamp(b0, lo, hi), 0);
  vec4 t10 = texelFetch(colortex9, clamp(b0 + ivec2(1, 0), lo, hi), 0);
  vec4 t01 = texelFetch(colortex9, clamp(b0 + ivec2(0, 1), lo, hi), 0);
  vec4 t11 = texelFetch(colortex9, clamp(b0 + ivec2(1, 1), lo, hi), 0);
  float t_ref = mix(mix(t00.a, t10.a, fb.x), mix(t01.a, t11.a, fb.x), fb.y);
  vec4 w = vec4((1.0 - fb.x) * (1.0 - fb.y), fb.x * (1.0 - fb.y), (1.0 - fb.x) * fb.y, fb.x * fb.y);
  w *= 0.35 + 0.65 * exp(-4.0 * abs(vec4(t00.a, t10.a, t01.a, t11.a) - vec4(t_ref)));
  vec4 base = (t00 * w.x + t10 * w.y + t01 * w.z + t11 * w.w) / max(w.x + w.y + w.z + w.w, 0.0001);
  float t0;
  float t1;
  if (!cloud_span(dir, t0, t1)) {
    return base;
  }
  // A dense 5 by 5 gaussian resample around the pixel position (distance measured to the true texel centres), only where the
  // neighbourhood holds cloud. A sparse ring with a stride of two texels left a visible mosaic of 4 to 8 px at the edge,
  // most of all at night, where the cloud against sky contrast is a few display levels. The width grows with the cloud
  // distance and is never below the night value. The edge stops (alpha and luma) keep bright thin edges.
  float night = sky_night_amount();
  float rad = max(2.2 * (2.0 / CLOUD_BUF_DIV) * smoothstep(250.0, 2400.0, t0), 2.2 * (2.0 / CLOUD_BUF_DIV) * night);
#if CLOUD_QUALITY == 1
  // One texel covers 4 by 4 pixels and carries more march noise, so the ring is on at every distance and wider at range.
  rad = max(max(rad, 1.0), 1.65 * smoothstep(250.0, 2400.0, t0));
#endif
  float stop_k = 1.0 - 0.85 * night;
  if (rad < 0.7) {
    return base;
  }
  ivec2 nc = ivec2(floor(uv * texels));
  float amin = min(min(t00.a, t10.a), min(t01.a, t11.a));
  if (amin > 0.999) {
    float ac = min(min(texelFetch(colortex9, clamp(nc + ivec2(-2, -2), lo, hi), 0).a, texelFetch(colortex9, clamp(nc + ivec2(2, -2), lo, hi), 0).a),
                   min(texelFetch(colortex9, clamp(nc + ivec2(-2, 2), lo, hi), 0).a, texelFetch(colortex9, clamp(nc + ivec2(2, 2), lo, hi), 0).a));
    if (ac > 0.999) {
      return base;
    }
  }
  float sig = 0.8 + 0.35 * rad;
  float lb = luma(base.rgb) + 0.05;
  vec2 pc = uv * texels;
  vec4 acc = vec4(0.0);
  float ws = 0.0;
  for (int j = -2; j <= 2; j++) {
    for (int i = -2; i <= 2; i++) {
      ivec2 tc = nc + ivec2(i, j);
      vec2 dp = vec2(tc) + 0.5 - pc;
      vec4 t = texelFetch(colortex9, clamp(tc, lo, hi), 0);
      float wt = exp(-dot(dp, dp) / (2.0 * sig * sig)) * exp(-stop_k * (6.0 * abs(t.a - base.a) + 3.0 * abs(luma(t.rgb) - luma(base.rgb)) / lb));
      acc += t * wt;
      ws += wt;
    }
  }
  return acc / max(ws, 0.0001);
}
#else
vec4 cloud_half_sample(vec2 uv, vec3 dir) {
  ivec2 hs = textureSize(colortex9, 0);
  vec2 pf = uv * vec2(viewWidth, viewHeight) / CLOUD_BUF_DIV;
  ivec2 c0 = ivec2(floor(pf));
  ivec2 lo = ivec2(0);
  ivec2 hi = hs - 1;
  vec2 fb = pf - 0.5 - floor(pf - 0.5);
  ivec2 b0 = ivec2(floor(pf - 0.5));
  float ta = texelFetch(colortex9, clamp(b0, lo, hi), 0).a;
  float tb = texelFetch(colortex9, clamp(b0 + ivec2(1, 0), lo, hi), 0).a;
  float tc = texelFetch(colortex9, clamp(b0 + ivec2(0, 1), lo, hi), 0).a;
  float td = texelFetch(colortex9, clamp(b0 + ivec2(1, 1), lo, hi), 0).a;
  float t_ref = mix(mix(ta, tb, fb.x), mix(tc, td, fb.x), fb.y);
  vec4 acc = vec4(0.0);
  float ws = 0.0;
  for (int oy = -1; oy <= 1; oy++) {
    for (int ox = -1; ox <= 1; ox++) {
      ivec2 tc2 = c0 + ivec2(ox, oy);
      vec4 t = texelFetch(colortex9, clamp(tc2, lo, hi), 0);
      vec2 dp = vec2(tc2) + 0.5 - pf;
      float w = exp(-1.6 * dot(dp, dp) - 8.0 * abs(t.a - t_ref));
      acc += t * w;
      ws += w;
    }
  }
  return acc / max(ws, 0.0001);
}
#endif
#endif

#if defined(LF_ACTIVE) && !defined(LOD_PATH)
layout(rgba8) uniform image3D lightfield;
#endif

#if DEBUG_VIEW == 24
// Rows from the top, linear values before exposure: sky ambient for an up, a side and a down normal at sky light 1,
// light_color, light_direction as 0.5 + 0.5 * dir, block light at light 1 for an up normal, sky radiance up and level.
vec3 ambient_debug_panel(ivec2 p) {
  int row = int(floor((1.0 - (float(p.y) + 0.5) / viewHeight) * 8.0));
  vec3 up = vec3(0.0, 1.0, 0.0);
  if (row == 0) {
    return sky_ambient(up, 1.0);
  } else if (row == 1) {
    return sky_ambient(vec3(0.0, 0.0, 1.0), 1.0);
  } else if (row == 2) {
    return sky_ambient(-up, 1.0);
  } else if (row == 3) {
    return light_color();
  } else if (row == 4) {
    return light_direction() * 0.5 + 0.5;
  } else if (row == 5) {
    return block_light(1.0, up, vec3(0.0), 0);
  } else if (row == 6) {
    return sky_radiance(up);
  } else {
    return sky_radiance(vec3(0.0, 0.0, 1.0));
  }
}
#endif

layout(location = 0) out vec4 out_color;

#if DIMENSION == 0
// The hand layer covers pixels marked in the alpha of colortex11. The arm writes no gbuffer, so these pixels are lit as
// the opaque world behind the hand (depthtex2 has no hand), never from the data under it.
uniform sampler2D colortex11;
uniform sampler2D depthtex2;
#endif

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
  vec2 uv = taa_unjitter_uv((vec2(px) + 0.5) / vec2(viewWidth, viewHeight));
  float depth = lighting_depth(px, uv);
#if DIMENSION == 0
  if (texelFetch(colortex11, px, 0).a > 0.5) {
    depth = texelFetch(depthtex2, px, 0).r;
  }
#endif
  vec3 rel = view_to_world_rel(view_pos_from_depth(uv, depth));
  float dist = length(rel);
  vec3 dir = rel / max(dist, 0.0001);
  vec3 col;
  if (depth >= 1.0) {
    vec3 sky = sky_radiance(dir);
#if DIMENSION == 0
    sky = fog_sky(sky, dir);
#endif
#if DIMENSION == -1 && NETHER_ATMOSPHERE >= 1
    // Void and unloaded pixels take the haze of a far surface, so they match the terrain fogged next to them.
    sky = nether_fog(sky, 256.0, dir);
#endif
    col = sky + sun_disk(dir);
#if DEBUG_VIEW == 15
    col = sun_disk(dir);
#endif
    col += vec3(blue(px, frameCounter) - 0.5) * min(luma(col) * 0.02, 0.00012);
#ifdef CLOUDS_ACTIVE
#ifdef CLOUD_BUFFERED
    vec4 cl = cloud_half_sample(uv, dir);
#else
    vec4 cl = cloud_layer(dir, sky);
#endif
#if LIGHTNING_FLASH > 0
    vec3 flash_g = lightning_gain(saturate(kLightning));
    col = col * (cl.a * (1.0 + 0.5 * flash_g)) + cl.rgb * (1.0 + 1.2 * flash_g);
#else
    col = col * cl.a + cl.rgb;
#endif
#endif
#if DEBUG_VIEW == 16
    col = sky_radiance(dir);
#elif DEBUG_VIEW == 17
#ifdef CLOUDS_ACTIVE
    col = sky_radiance(dir) * cl.a + cl.rgb;
#else
    col = sky_radiance(dir);
#endif
#endif
  } else {
    vec3 n;
    vec2 lm;
    vec3 albedo;
    float ao;
    int material;
    int flags;
    decode_gbuffer(texelFetch(colortex1, px, 0), texelFetch(colortex2, px, 0), n, lm, albedo, ao, material, flags);
    float ssao = 1.0;
#if AO_QUALITY > 0
    // ao_sky_term weights ssao by smoothstep(0.1, 0.7, sky light), exactly 0 for sky light <= 0.1. DEBUG_VIEW 20 shows ssao itself.
    if (dist < AO_REACH && (flags & (GB_FLAG_HAND | GB_FLAG_ENTITY)) == 0 && (lm.y > 0.1 || DEBUG_VIEW == 20)) {
      vec3 vp = view_pos_from_depth(uv, depth);
      bool foliage = (flags & GB_FLAG_FOLIAGE) != 0;
      ssao = ao_curve(ao_filtered(px, mat3(gbufferModelView) * n, vp, foliage), dist);
      if (foliage) {
        ssao = mix(1.0, ssao, AO_FOLIAGE_STRENGTH);
      }
    }
#endif
#ifdef WET_ACTIVE
    vec4 wet = wet_amount(albedo, n, lm.y, rel, dist, flags);
    float sun_vis;
    col = light_surface(wet_darken(srgb_to_linear(albedo), wet), n, lm, ao, flags, rel, ssao, sun_vis);
    if ((flags & GB_FLAG_LOD) == 0) {
      col = wet_shade(col, n, rel, dir, dist, sun_vis, wet);
    }
#else
    float sun_vis;
    col = light_surface(srgb_to_linear(albedo), n, lm, ao, flags, rel, ssao, sun_vis);
#endif
#if COMPAT_LABPBR
    col = labpbr_shade(col, srgb_to_linear(albedo), n, dir, lm, material, flags, sun_vis);
#endif
    if ((flags & GB_FLAG_HAND) != 0) {
      rel = vec3(0.0);
    }
#if DIMENSION == -1 && NETHER_ATMOSPHERE >= 1
    nether_heat = (flags & GB_FLAG_EMISSIVE) != 0 ? 1.0 : smoothstep(0.35, 0.95, lm.x);
#endif
    col = fog_apply(col, rel, dir);
#if DEBUG_VIEW == 1
    col = srgb_to_linear(albedo);
#elif DEBUG_VIEW == 2
    col = vec3(lm.y);
#elif DEBUG_VIEW == 3
    col = vec3(lm.x);
#elif DEBUG_VIEW == 4
    col = n * 0.5 + 0.5;
#elif DEBUG_VIEW == 12
#if AO_QUALITY > 0
    col = vec3(texelFetch(colortex4, px >> 1, 0).r);
#else
    col = vec3(1.0);
#endif
#elif DEBUG_VIEW == 20
    col = vec3(ssao);
#elif DEBUG_VIEW == 5
    col = block_light(1.0, 1.0, n, rel, flags) * 0.6;
#elif DEBUG_VIEW == 6
#ifdef LF_SAMPLE
    col = lf_debug_raw(rel, n).rgb;
#else
    col = vec3(1.0, 0.0, 1.0);
#endif
#elif DEBUG_VIEW == 8
#if defined(LF_ACTIVE) && !defined(LOD_PATH)
    col = imageLoad(lightfield, (ivec3(floor(rel + (cameraPosition - floor(cameraPosition)) + n * 0.55)) + ivec3(floor(cameraPosition))) & LF_MASK).rgb;
#else
    col = vec3(1.0, 0.0, 1.0);
#endif
#elif DEBUG_VIEW == 9
#if defined(LF_ACTIVE) && !defined(LOD_PATH)
    {
      ivec3 dbg_cell = (ivec3(floor(rel + (cameraPosition - floor(cameraPosition)) + n * 0.55)) + ivec3(floor(cameraPosition))) & LF_MASK;
      imageStore(lightfield, dbg_cell, vec4(1.0, 0.0, 0.0, 1.0));
      col = imageLoad(lightfield, dbg_cell).rgb;
    }
#else
    col = vec3(1.0, 0.0, 1.0);
#endif
#elif DEBUG_VIEW == 10
#ifdef LS_SAMPLE
    col = ls_debug_raw(rel, n).rgb;
#else
    col = vec3(1.0, 0.0, 1.0);
#endif
#elif DEBUG_VIEW == 11
#ifdef LS_SAMPLE
    col = vec3(ls_debug_raw(rel, n).a);
#else
    col = vec3(1.0, 0.0, 1.0);
#endif
#elif DEBUG_VIEW == 7
#ifdef LF_SAMPLE
    col = vec3(lf_debug_raw(rel, n).a);
#else
    col = vec3(1.0, 0.0, 1.0);
#endif
#elif DEBUG_VIEW == 22
    col = vec3(lm.x, lm.y, 0.0);
#elif DEBUG_VIEW == 25
    col = vec3(cloud_ground_shadow(rel));
#elif DEBUG_VIEW == 31
    col = vec3(1.0 - cloud_shadow_opacity(rel));
#elif DEBUG_VIEW == 39 && DIMENSION == 0
    col = vec3(cloudBuild);
#elif DEBUG_VIEW == 37
    col = vec3(0.8 * (1.0 - CLOUD_SHADOW_STRENGTH * cloud_shadow_opacity(rel)));
#elif DEBUG_VIEW == 38
#if defined(CS_MAP_ON)
    col = cloud_shadow_debug_lookup(rel);
#else
    col = vec3(1.0, 0.0, 1.0);
#endif
#endif
  }
#if DEBUG_VIEW == 24
  col = ambient_debug_panel(px);
#endif
#if DEBUG_VIEW == 36 && defined(CS_MAP_ON)
  col = cloud_shadow_debug_map(uv);
#endif
  out_color = vec4(hdr_safe(col), 1.0);
}

#endif

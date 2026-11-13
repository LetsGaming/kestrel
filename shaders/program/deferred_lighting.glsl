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

#ifdef CLOUD_HALF_RES
uniform sampler2D colortex9;

// Reads the half size cloud buffer by hand, so it does not depend on the sampler filter of colortex9. 3 by 3 taps,
// weighted by the distance to the pixel and by the difference between each tap transmittance and the bilinear
// transmittance, so thin bright edges stay put and do not bleed into clear sky. The texels are premultiplied.
#if CLOUD_DENOISE
// The accumulated buffer is already smooth, so a plain 2 by 2 bilinear blend does the upsample. The transmittance term only
// protects bright thin edges, and its floor keeps every tap in the blend so no dither pattern survives. No depth term is
// needed: the cloud color never depends on scene depth.
vec4 cloud_half_sample(vec2 uv) {
  ivec2 hs = textureSize(colortex9, 0);
  ivec2 lo = ivec2(0);
  ivec2 hi = hs - 1;
  vec2 pf = uv * vec2(hs) - 0.5;
  ivec2 b0 = ivec2(floor(pf));
  vec2 fb = pf - vec2(b0);
  vec4 t00 = texelFetch(colortex9, clamp(b0, lo, hi), 0);
  vec4 t10 = texelFetch(colortex9, clamp(b0 + ivec2(1, 0), lo, hi), 0);
  vec4 t01 = texelFetch(colortex9, clamp(b0 + ivec2(0, 1), lo, hi), 0);
  vec4 t11 = texelFetch(colortex9, clamp(b0 + ivec2(1, 1), lo, hi), 0);
  float t_ref = mix(mix(t00.a, t10.a, fb.x), mix(t01.a, t11.a, fb.x), fb.y);
  vec4 w = vec4((1.0 - fb.x) * (1.0 - fb.y), fb.x * (1.0 - fb.y), (1.0 - fb.x) * fb.y, fb.x * fb.y);
  w *= 0.35 + 0.65 * exp(-4.0 * abs(vec4(t00.a, t10.a, t01.a, t11.a) - vec4(t_ref)));
  vec4 acc = t00 * w.x + t10 * w.y + t01 * w.z + t11 * w.w;
  return acc / max(w.x + w.y + w.z + w.w, 0.0001);
}
#else
vec4 cloud_half_sample(vec2 uv) {
  ivec2 hs = textureSize(colortex9, 0);
  vec2 pf = uv * vec2(hs);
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

layout(location = 0) out vec4 out_color;

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
  vec2 uv = taa_unjitter_uv((vec2(px) + 0.5) / vec2(viewWidth, viewHeight));
  float depth = combined_depth(px);
  vec3 rel = view_to_world_rel(view_pos_from_depth(uv, depth));
  float dist = length(rel);
  vec3 dir = rel / max(dist, 0.0001);
  vec3 col;
  if (depth >= 1.0) {
    vec3 sky = sky_radiance(dir);
#if DIMENSION == 0
    sky = fog_sky(sky, dir);
#endif
    col = sky + sun_disk(dir);
    col += vec3(blue(px, frameCounter) - 0.5) * min(luma(col) * 0.02, 0.00012);
#ifdef CLOUDS_ACTIVE
#ifdef CLOUD_HALF_RES
    vec4 cl = cloud_half_sample(uv);
#else
    vec4 cl = cloud_layer(dir, sky);
#endif
    col = col * cl.a + cl.rgb;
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
    if (dist < AO_REACH && (flags & GB_FLAG_HAND) == 0) {
      vec3 vp = view_pos_from_depth(uv, depth);
      ssao = ao_curve(ao_filtered(px, mat3(gbufferModelView) * n, vp), dist);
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
    col = vec3(ssao);
#elif DEBUG_VIEW == 5
    col = block_light(1.0, n, rel, flags) * 0.6;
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
#endif
  }
  out_color = vec4(hdr_safe(col), 1.0);
}

#endif

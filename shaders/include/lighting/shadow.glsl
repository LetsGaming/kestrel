#ifndef INCLUDE_SHADOW
#define INCLUDE_SHADOW 1

#if COMPAT_SHADOW_MANUAL_COMPARE && !defined(SHADOW_MANUAL_COMPARE)
#define SHADOW_MANUAL_COMPARE 1
#endif

// Shadow map constants read by Iris. They appear in every program that includes this file (the shadow
// programs and the lit fragment programs) so the pack directives are found wherever Iris scans.
#if DIMENSION == 0 && !defined(LOD_PATH)
const int shadowMapResolution = SHADOW_QUALITY;
#ifdef SHADOW_MANUAL_COMPARE
const bool shadowHardwareFiltering = false;
#else
const bool shadowHardwareFiltering = true;
#endif
const float shadowDistanceRenderMul = 1.0;
#if SHADOW_DISTANCE == 64
const float shadowDistance = 64.0;
#elif SHADOW_DISTANCE == 96
const float shadowDistance = 96.0;
#elif SHADOW_DISTANCE == 160
const float shadowDistance = 160.0;
#elif SHADOW_DISTANCE == 192
const float shadowDistance = 192.0;
#else
const float shadowDistance = 128.0;
#endif
// Camera snapping step in light space blocks: 24 * distance / resolution, which is exactly 12 shadow texels,
// so the texel grid stays world-fixed between snaps.
#if SHADOW_DISTANCE == 64
#if SHADOW_QUALITY == 1024
const float shadowIntervalSize = 1.5;
#elif SHADOW_QUALITY == 2048
const float shadowIntervalSize = 0.75;
#else
const float shadowIntervalSize = 1.0;
#endif
#elif SHADOW_DISTANCE == 96
#if SHADOW_QUALITY == 1024
const float shadowIntervalSize = 2.25;
#elif SHADOW_QUALITY == 2048
const float shadowIntervalSize = 1.125;
#else
const float shadowIntervalSize = 1.5;
#endif
#elif SHADOW_DISTANCE == 160
#if SHADOW_QUALITY == 1024
const float shadowIntervalSize = 3.75;
#elif SHADOW_QUALITY == 2048
const float shadowIntervalSize = 1.875;
#else
const float shadowIntervalSize = 2.5;
#endif
#elif SHADOW_DISTANCE == 192
#if SHADOW_QUALITY == 1024
const float shadowIntervalSize = 4.5;
#elif SHADOW_QUALITY == 2048
const float shadowIntervalSize = 2.25;
#else
const float shadowIntervalSize = 3.0;
#endif
#else
#if SHADOW_QUALITY == 1024
const float shadowIntervalSize = 3.0;
#elif SHADOW_QUALITY == 2048
const float shadowIntervalSize = 1.5;
#else
const float shadowIntervalSize = 2.0;
#endif
#endif
#endif

// Radial distortion k: r' = r / (r * (1 - k) + k) on the shadow clip xy. Texel density relative to the
// undistorted map is 1/k at the center and k at the rim (r = 1 is the shadow distance).
#if SHADOW_DISTORT_K == 40
#define SHADOW_DISTORT 0.40
#elif SHADOW_DISTORT_K == 50
#define SHADOW_DISTORT 0.50
#else
#define SHADOW_DISTORT 0.30
#endif
#define SHADOW_DIST_F float(SHADOW_DISTANCE)
#define SHADOW_FADE_A (float(SHADOW_FADE_START) * 0.01)
#define SHADOW_FADE_B min(0.98, max(1.0 - 16.0 / SHADOW_DIST_F, SHADOW_FADE_A + 0.15))
// Kernel radius in shadow texels near the player and its growth toward the rim of the map (fraction of the near
// radius). The rim radius stays the same at every softness, so the shadow never visibly stops: SHADOW_SOFTNESS only
// changes how tight the near field is. 4 taps cannot cover a wide kernel without grain, so they grow less.
// Softness 2 is the previous kernel (1.5, rim 3.9 with 6 taps and 2.7 with 4 taps).
#if SHADOW_FILTER_TAPS >= 6
#if SHADOW_SOFTNESS == 0
#define SHADOW_KERNEL_TEXELS 0.9
#define SHADOW_KERNEL_GROWTH 3.33
#elif SHADOW_SOFTNESS == 1
#define SHADOW_KERNEL_TEXELS 1.2
#define SHADOW_KERNEL_GROWTH 2.25
#else
#define SHADOW_KERNEL_TEXELS 1.5
#define SHADOW_KERNEL_GROWTH 1.6
#endif
#else
#if SHADOW_SOFTNESS == 0
#define SHADOW_KERNEL_TEXELS 0.9
#define SHADOW_KERNEL_GROWTH 2.0
#elif SHADOW_SOFTNESS == 1
#define SHADOW_KERNEL_TEXELS 1.2
#define SHADOW_KERNEL_GROWTH 1.25
#else
#define SHADOW_KERNEL_TEXELS 1.5
#define SHADOW_KERNEL_GROWTH 0.8
#endif
#endif
// Share of the sun that reaches terrain beyond the shadow map: an estimate of terrain self shadowing.
#define SUN_FAR_PRIOR 0.82

vec2 shadow_distort(vec2 xy) {
  return xy / (length(xy) * (1.0 - SHADOW_DISTORT) + SHADOW_DISTORT);
}

#if !defined(SHADOW_PASS)

#include "/include/uniforms.glsl"
#include "/include/gbuffer.glsl"
#include "/include/math.glsl"

// Slope shade for terrain that has no shadow map. FAR_SHADE 0 returns 1. The N.L part already multiplies the
// direct light, so only a half strength wrap term is added here.
float far_shade_term(vec3 n, vec3 l) {
#if FAR_SHADE > 0
  float wrap = pow(saturate(dot(n, l) * 0.5 + 0.5), 1.5);
  return (0.6 + 0.4 * n.y) * mix(1.0, wrap, 0.5);
#else
  return 1.0;
#endif
}

// Sky light stand-in used where no shadow map exists (fade zone, LOD pixels, other dimensions).
float shadow_fallback(float sky_lm) {
  return smoothstep(0.55, 0.95, sky_lm);
}

// Hook for the later LOD screen space sun march. LOD pixels lie beyond the shadow map today.
float lod_sun_visibility(float sky_lm, vec3 n, vec3 l) {
  return shadow_fallback(sky_lm) * far_shade_term(n, l) * SUN_FAR_PRIOR;
}

#if DIMENSION == 0 && defined(STAGE_FRAGMENT) && !defined(LOD_PATH)

#include "/include/noise.glsl"

uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
#ifdef SHADOW_MANUAL_COMPARE
uniform sampler2D shadowtex1;
#else
uniform sampler2DShadow shadowtex1;
#endif

float shadow_texel_world(float r) {
  float d = r * (1.0 - SHADOW_DISTORT) + SHADOW_DISTORT;
  return (2.0 * SHADOW_DIST_F / float(SHADOW_QUALITY)) * d * d / SHADOW_DISTORT;
}

float shadow_tap(vec2 uv, float z) {
#ifdef SHADOW_MANUAL_COMPARE
  return step(z, textureLod(shadowtex1, uv, 0.0).r);
#else
  return textureLod(shadowtex1, vec3(uv, z), 0.0);
#endif
}

vec3 shadow_clip_pos(vec3 rel) {
  vec3 sv = (shadowModelView * vec4(rel, 1.0)).xyz;
  return (shadowProjection * vec4(sv, 1.0)).xyz;
}

// rel is the camera relative world position, n a unit world normal, l the unit world direction to the light.
float shadow_visibility(vec3 rel, vec3 n, vec3 l, float sky_lm, int flags) {
  float fb = shadow_fallback(sky_lm);
  if ((flags & (GB_FLAG_LOD | GB_FLAG_NO_SHADOW)) != 0) {
    return lod_sun_visibility(sky_lm, n, l);
  }
  float ndl = dot(n, l);
#if FOLIAGE_SSS
  // Leaf quads have no meaningful front side. Look up the map from the sun facing side.
  if (ndl < 0.0 && (flags & GB_FLAG_FOLIAGE) != 0) {
    n = -n;
    ndl = -ndl;
  }
#endif
  if (ndl <= 0.0005) {
    return fb;
  }
  float fb_far = fb * far_shade_term(n, l);
  vec3 sc0 = shadow_clip_pos(rel);
  float texel = shadow_texel_world(min(length(sc0.xy), 1.0));
  float sin_t = sqrt(max(1.0 - ndl * ndl, 0.0));
  float tan_t = min(sin_t / max(ndl, 0.08), 4.0);
  vec3 sc = shadow_clip_pos(rel + n * (texel * (0.5 + 1.5 * sin_t)));

  float extent = max(length(sc.xy), abs(sc.z));
  float fade = 1.0 - far_fade(extent, SHADOW_FADE_A, SHADOW_FADE_B);
  float fb_prior = fb_far * mix(1.0, SUN_FAR_PRIOR, fade);
  if (fade >= 0.999) {
    return fb_prior;
  }

  vec2 uv = shadow_distort(sc.xy) * 0.5 + 0.5;
  float depth_per_block = 0.5 * abs(shadowProjection[2][2]);
  float kernel = SHADOW_KERNEL_TEXELS * (1.0 + SHADOW_KERNEL_GROWTH * smoothstep(0.15, 0.9, length(sc.xy)));
#if SHADOW_RECEIVER_BIAS == 1
  float z = sc.z * 0.5 + 0.5 - texel * 0.35 * depth_per_block;
  mat3 smv = mat3(shadowModelView);
  vec2 plane_grad = vec2(dot(n, vec3(smv[0][0], smv[1][0], smv[2][0])), dot(n, vec3(smv[0][1], smv[1][1], smv[2][1]))) /
                    max(ndl, 0.08);
  float plane_len = length(plane_grad);
  plane_grad *= min(plane_len, 4.0) / max(plane_len, 1e-5);
  float sc_len = max(length(sc.xy), 1e-4);
  vec2 rv = sc.xy / sc_len;
  vec2 tv = vec2(-rv.y, rv.x);
  float tang_scale = SHADOW_DISTORT / (min(sc_len, 1.0) * (1.0 - SHADOW_DISTORT) + SHADOW_DISTORT);
#else
  float z = sc.z * 0.5 + 0.5 - texel * (0.5 + kernel * tan_t) * depth_per_block;
#endif

  float rot = blue(ivec2(gl_FragCoord.xy), frameCounter) * 6.2831853;
  float radius_uv = kernel / float(SHADOW_QUALITY);
  float sum = 0.0;
#if SHADOW_FILTER == 1
  float wsum = 0.0;
#endif
  for (int i = 0; i < SHADOW_FILTER_TAPS; i++) {
    float a = float(i) * 2.39996323 + rot;
    float rr = sqrt((float(i) + 0.5) / float(SHADOW_FILTER_TAPS));
    vec2 dir = vec2(cos(a), sin(a));
#if SHADOW_RECEIVER_BIAS == 1
    vec2 o = dir * (rr * kernel);
    vec2 w_clip = rv * (dot(o, rv) * texel) + tv * (dot(o, tv) * texel * tang_scale);
    float zt = z + dot(plane_grad, w_clip) * depth_per_block;
#else
    float zt = z;
#endif
#if SHADOW_FILTER == 1
    float wt = 1.0 - 0.8 * rr;
    sum += wt * shadow_tap(uv + dir * (rr * radius_uv), zt);
    wsum += wt;
#else
    sum += shadow_tap(uv + dir * (rr * radius_uv), zt);
#endif
  }
#if SHADOW_FILTER == 1
  float vis = sum / wsum;
#else
  float vis = sum / float(SHADOW_FILTER_TAPS);
#endif
  float gate = smoothstep(0.05, 0.25, sky_lm);
  return mix(vis * gate, fb_prior, fade);
}

#else

float shadow_visibility(vec3 rel, vec3 n, vec3 l, float sky_lm, int flags) {
#if DIMENSION == 0
  return lod_sun_visibility(sky_lm, n, l);
#else
  return 1.0;
#endif
}

#endif

#endif

#endif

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
#define SHADOW_DISTORT 0.30
#define SHADOW_DIST_F float(SHADOW_DISTANCE)
#define SHADOW_FADE_A (float(SHADOW_FADE_START) * 0.01)
#define SHADOW_FADE_B min(0.98, max(1.0 - 16.0 / SHADOW_DIST_F, SHADOW_FADE_A + 0.15))
// Kernel radius in shadow texels near the player and its growth toward the rim of the map (fraction of the near
// radius). The rim radius stays the same at every softness, so the shadow never visibly stops: SHADOW_SOFTNESS only
// changes how tight the near field is. The rim radius is 3.9 texels with 6 taps and 2.7 with 4 taps: 4 taps cannot
// cover a wide kernel without grain.
// The tap count follows Shadow Detail: the 1024 map takes 4 taps, the larger maps take 6.
#if SHADOW_QUALITY >= 1536
#define SHADOW_FILTER_TAPS 6
#else
#define SHADOW_FILTER_TAPS 4
#endif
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

// Sun share without a shadow map lookup: the sky light stand-in with the far slope shade. LOD pixels use it, as they
// lie beyond the shadow map.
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
// Filter taps lie on a golden angle spiral, rotated per pixel. These are cos and sin of i * 2.39996323 for the six possible taps.
const vec2 SHADOW_TAP_DIR[6] = vec2[6](
  vec2(1.000000000, 0.000000000),
  vec2(-0.737368878, 0.675490294),
  vec2(0.087425725, -0.996171041),
  vec2(0.608438860, 0.793600752),
  vec2(-0.984713485, -0.174181951),
  vec2(0.843755296, -0.536728051)
);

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
  // gate below is exactly 0 for sky_lm <= 0.05, so the result is mix(0.0, fb_prior, fade) whatever the taps return.
  if (sky_lm <= 0.05) {
    return mix(0.0, fb_prior, fade);
  }

  vec2 uv = shadow_distort(sc.xy) * 0.5 + 0.5;
  float depth_per_block = 0.5 * abs(shadowProjection[2][2]);
  float kernel = SHADOW_KERNEL_TEXELS * (1.0 + SHADOW_KERNEL_GROWTH * smoothstep(0.15, 0.9, length(sc.xy)));
  float z = sc.z * 0.5 + 0.5 - texel * (0.5 + kernel * tan_t) * depth_per_block;

  float rot = blue(ivec2(gl_FragCoord.xy), noise_frame()) * 6.2831853;
  vec2 rot_cs = vec2(cos(rot), sin(rot));
  float radius_uv = kernel / float(SHADOW_QUALITY);
  float sum = 0.0;
  for (int i = 0; i < SHADOW_FILTER_TAPS; i++) {
    vec2 b = SHADOW_TAP_DIR[i];
    vec2 dir = vec2(b.x * rot_cs.x - b.y * rot_cs.y, b.x * rot_cs.y + b.y * rot_cs.x);
    float rr = sqrt((float(i) + 0.5) / float(SHADOW_FILTER_TAPS));
    sum += shadow_tap(uv + dir * (rr * radius_uv), z);
  }
  float vis = sum / float(SHADOW_FILTER_TAPS);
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

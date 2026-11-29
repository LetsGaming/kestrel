#ifndef INCLUDE_DIMVOL
#define INCLUDE_DIMVOL 1

// End glowing fog patches (END_AIR). One reduced size march pass (deferred3 in world1) writes colortex10; the composite
// blend pass adds it with a depth aware upsample (rgb light, a capped view depth of the marched texel). It reuses the
// Overworld VL buffer, so the pass costs no extra memory. The light is additive only. Include after settings.glsl and uniforms.glsl.

#if !defined(LOD_PATH) && DIMENSION == 1 && END_AIR > 0
#define DIMVOL_ACTIVE 1
#endif

#ifdef DIMVOL_ACTIVE

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/sky/sky.glsl"
#include "/include/noise.glsl"

#if VL_QUALITY == 2
#define DIMVOL_DIV 2
#else
#define DIMVOL_DIV 4
#endif

#define DIMVOL_MAX_DIST 150.0
#if END_AIR == 3
#define DIMVOL_STEPS 10
#define DIMVOL_GAIN 0.24
#elif END_AIR == 2
#define DIMVOL_STEPS 8
#define DIMVOL_GAIN 0.16
#else
#define DIMVOL_STEPS 6
#define DIMVOL_GAIN 0.10
#endif

#define DIMVOL_SOFT_CAP 0.6

float dimvol_depth_key(float view_z) {
  return min(view_z, DIMVOL_MAX_DIST);
}

#ifdef DIMVOL_MARCH_PASS

uniform sampler3D cloud_shape3d;

// The patches drift along x. The noise scales 50, 14 and 20 repeat every 48, 171.4 and 120 blocks, so 2400 blocks (a whole
// number of repeats for all three) in 3600 s keeps the fog continuous when frameTimeCounter wraps.
#define DIMVOL_DRIFT (2400.0 / 3600.0)

// One channel of the tiling 3D noise. scale is repeats per 2400 blocks, the y axis is stretched to match.
float dimvol_noise(vec3 p, float scale) {
  return textureLod(cloud_shape3d, vec3(p.x, 2.0 * p.y, p.z) * (scale / 2400.0), 0.0).g;
}

vec3 dimvol_march(vec3 dir, float t_end, float jit) {
  float t0 = 8.0;
  if (t_end <= t0 + 1.0) {
    return vec3(0.0);
  }
  float dt = (t_end - t0) / float(DIMVOL_STEPS);
  float t = t0 + dt * jit;
  float tm = frameTimeCounter;
  vec3 idir = normalize(vec3(0.0, 80.0, 0.0) - cameraPosition);
  float fwd = max(dot(dir, idir), 0.0);
  float phase = 0.5 + pow(fwd, 4.0);
  vec3 acc = vec3(0.0);
  float trans = 1.0;
  for (int i = 0; i < DIMVOL_STEPS; i++) {
    vec3 p = cameraPosition + dir * t;
    p.x += tm * DIMVOL_DRIFT;
    float shell = smoothstep(8.0, 36.0, t) * (1.0 - smoothstep(100.0, 150.0, t));
    float patch_n = smoothstep(0.5, 0.78, dimvol_noise(p, 50.0));
    patch_n *= 0.6 + 0.8 * dimvol_noise(p, 14.0);
    float cm = smoothstep(0.35, 0.65, dimvol_noise(p + vec3(37.0, 11.0, 5.0), 20.0));
    vec3 c = mix(vec3(0.55, 0.25, 1.0), vec3(0.12, 0.60, 0.95), cm);
    float dens = 0.02 * patch_n * shell;
    acc += trans * dt * dens * c * phase;
    trans *= exp(-dens * dt * 0.3);
    t += dt;
  }
  return acc * DIMVOL_GAIN;
}

#else

uniform sampler2D colortex10;

// Depth aware 4 tap upsample of colortex10 (rgb light, a capped view depth of the texel that was marched). Same scheme
// as vl_upsample: blue noise moves the tap center by up to half a texel, a tap marched deeper than this pixel is scaled
// by the squared depth ratio, and the floor term picks the closest tap in depth when all disagree.
vec3 dimvol_upsample(ivec2 px) {
  vec2 res = vec2(viewWidth, viewHeight);
  float d = texelFetch(depthtex1, px, 0).r;
  float zf = DIMVOL_MAX_DIST;
  if (d < 1.0) {
    zf = dimvol_depth_key(-view_pos_from_depth((vec2(px) + 0.5) / res, d).z);
  }
  if (zf <= 4.0) {
    return vec3(0.0);
  }
  ivec2 hs = textureSize(colortex10, 0);
#if DIMVOL_SMOOTH > 0
#if DIMVOL_SMOOTH == 2
  const int TN = 4;
  const float inv2s2 = 1.0 / (2.0 * 1.1 * 1.1);
#else
  const int TN = 3;
  const float inv2s2 = 1.0 / (2.0 * 0.8 * 0.8);
#endif
  vec2 p = (vec2(px) + 0.5) / res * vec2(hs) - 0.5;
  ivec2 i0 = TN == 3 ? ivec2(floor(p + 0.5)) - 1 : ivec2(floor(p)) - 1;
  vec3 sum = vec3(0.0);
  float wsum = 0.0;
  for (int k = 0; k < TN * TN; k++) {
    ivec2 o = ivec2(k % TN, k / TN);
    vec2 dv = vec2(i0 + o) - p;
    vec4 s = texelFetch(colortex10, clamp(i0 + o, ivec2(0), hs - 1), 0);
    float bw = exp(-dot(dv, dv) * inv2s2);
    float rel = min(abs(s.a - zf) / (0.03 * zf + 0.1), 8.0);
    float w = bw * exp2(-rel * 3.0) + 0.002 * exp2(-rel);
    float deep = min(zf / max(s.a, 1.0), 1.0);
    sum += s.rgb * (w * deep * deep);
    wsum += w;
  }
  return sum / wsum;
#else
  int jf = TAA_ENABLED == 1 ? frameCounter : 0;
  vec2 jit = vec2(blue(px, jf), blue(px + ivec2(113, 71), jf)) - 0.5;
  vec2 p = (vec2(px) + 0.5) / res * vec2(hs) - 0.5 + jit * 0.9;
  ivec2 i0 = ivec2(floor(p));
  vec2 f = p - vec2(i0);
  vec3 sum = vec3(0.0);
  float wsum = 0.0;
  for (int k = 0; k < 4; k++) {
    ivec2 o = ivec2(k & 1, k >> 1);
    vec4 s = texelFetch(colortex10, clamp(i0 + o, ivec2(0), hs - 1), 0);
    float bw = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
    float rel = min(abs(s.a - zf) / (0.03 * zf + 0.1), 8.0);
    float w = bw * exp2(-rel * 3.0) + 0.002 * exp2(-rel);
    float deep = min(zf / max(s.a, 1.0), 1.0);
    sum += s.rgb * (w * deep * deep);
    wsum += w;
  }
  return sum / wsum;
#endif
}

#endif

#endif

#endif

#ifndef INCLUDE_NETHER_FOG
#define INCLUDE_NETHER_FOG 1

// The Nether air: nether_fog and its value noise. Part of sky/fog.glsl, which declares fog_airmass before it includes
// this file.

#include "/include/sky/sky.glsl"
#include "/include/math.glsl"

#if DIMENSION == -1
// 0 to 1 weight of a lava lit surface (block light), set by the opaque lighting pass before fog_apply. Warms the haze in
// front of that surface. Other callers leave it at 0.
float nether_heat = 0.0;

float nether_hash(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.zyx + 31.32);
  return fract((p.x + p.y) * p.z);
}

// Smooth value noise, 0 to 1, one tap at a time. Cheap and needs no texture, so it also works in the Voxy path.
float nether_vnoise(vec3 p) {
  vec3 i = floor(p);
  vec3 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = mix(mix(nether_hash(i), nether_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
                mix(nether_hash(i + vec3(0.0, 1.0, 0.0)), nether_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
  float b = mix(mix(nether_hash(i + vec3(0.0, 0.0, 1.0)), nether_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
                mix(nether_hash(i + vec3(0.0, 1.0, 1.0)), nether_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
  return mix(a, b, f.z);
}

// Nether air over a path of length dist along dir. Tier 0: vanilla-like linear fog. Tier 1 and up: closed form height
// and distance fog, a warm layer near the lava level, dark ash that absorbs near the ceiling, and a ground fog with a
// flat top. Every term is a transmittance, so the scene is darkened and replaced, never only added to.
vec3 nether_fog(vec3 color, float dist, vec3 dir) {
#if NETHER_ATMOSPHERE == 0
  return mix(color, nether_fog_flat(), saturate((dist * FOG_DENSITY - 10.0) / 86.0));
#else
  float tm = 0.0;
#ifndef LOD_PATH
  tm = frameTimeCounter;
#endif
  float ph = tm * (6.2831853 / 180.0);
  vec3 ps = (cameraPosition + dir * (min(dist, 100.0) * 0.5)) * (1.0 / 80.0) + 0.4 * vec3(sin(ph), 0.0, cos(ph));
  float n = nether_vnoise(ps);
  float ym = nether_ray_y(dir.y, dist);
  float y0 = cameraPosition.y;
  // Haze paths start thin: under 60 blocks the path shrinks in proportion, so near rock keeps its black level.
  float dn = dist * min(1.0, dist * (1.0 / 60.0));
  float od_air = FOG_DENSITY * (1.0 + 0.3 * (n * 2.0 - 1.0)) * (0.0030 * dn + 0.0075 * fog_airmass(y0, dir.y, dn, 32.0, 56.0));
  float wr = dist * (1.0 / 192.0);
  wr *= wr;
  float od_wall = 5.0 * wr * wr;
  float od_pool = FOG_DENSITY * 0.035 * fog_airmass(y0, dir.y, dn, 38.0, 2.5);
  float k_i = NETHER_INTENSITY;
  float od_sulfur = FOG_DENSITY * 0.0045 * k_i * fog_airmass(y0, dir.y, dn, 62.0, 16.0) * (0.7 + 0.6 * n);
  float od_ash = FOG_DENSITY * 0.0075 * k_i * dist * smoothstep(55.0, 105.0, ym) * (0.6 + 0.8 * n);
  vec3 warm = nether_warm();
  float heat = nether_heat * nether_heat;
  vec3 warm_heat = warm * max(1.0, 0.075 / luma(warm));
  vec3 c_air = mix(mix(nether_palette(), warm, 0.45 * (1.0 - smoothstep(28.0, 95.0, ym))), warm_heat, 0.7 * nether_heat);
  vec3 c_pool = mix(warm, vec3(0.90, 0.80, 0.25) * luma(warm), 0.3) * 1.3;
  vec3 c_sulfur = vec3(0.95, 0.78, 0.22) * luma(warm) * (1.0 + 2.0 * nether_heat) * k_i;
  float t_air = exp(-(od_air + od_wall));
  vec3 res = color * t_air + c_air * (1.0 - t_air);
  float t_sulfur = exp(-od_sulfur);
  res = res * t_sulfur + c_sulfur * (1.0 - t_sulfur);
  float t_pool = exp(-od_pool);
  res = res * t_pool + c_pool * (1.0 - t_pool);
  float t_glow = t_air * t_sulfur * t_pool;
  vec3 c_glow = vec3(1.0, 0.48, 0.14) * (0.22 * k_i * (0.35 + 0.65 * (1.0 - smoothstep(55.0, 125.0, ym))));
  res += c_glow * (heat * (0.2 + 0.8 * (1.0 - t_glow)));
  float t_ash = exp(-od_ash);
  float band = smoothstep(52.0, 78.0, ym) * (1.0 - smoothstep(88.0, 112.0, ym));
  return res * t_ash + warm * (1.2 * k_i * band * (1.0 - t_ash));
#endif
}
#endif

#endif

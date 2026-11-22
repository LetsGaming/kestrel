#ifndef INCLUDE_NETHER_POST
#define INCLUDE_NETHER_POST 1

// Nether screen effects. Tier 3 march volume (written by world-1/deferred3, composed in composite_blend), embers
// (tier 2 and up, NETHER_EMBERS) and heat shimmer (NETHER_SHIMMER). Every symbol is Nether only. Include after
// settings.glsl and uniforms.glsl.

#if !defined(LOD_PATH) && DIMENSION == -1
#if NETHER_ATMOSPHERE >= 3
#define NETHERVOL_ACTIVE 1
#endif
#if NETHER_ATMOSPHERE >= 2 && NETHER_EMBERS
#define NETHER_EMBERS_ACTIVE 1
#endif
#if NETHER_SHIMMER
#define NETHER_SHIMMER_ACTIVE 1
#endif
#endif

#if defined(NETHERVOL_ACTIVE) || defined(NETHER_EMBERS_ACTIVE) || defined(NETHER_SHIMMER_ACTIVE)

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/sky/sky.glsl"
#include "/include/gbuffer.glsl"

#if VL_QUALITY == 2
#define NETHERVOL_DIV 2
#else
#define NETHERVOL_DIV 4
#endif
#define NETHERVOL_STEPS 12
#define NETHERVOL_T0 6.0
#define NETHERVOL_T1 112.0

#endif

#ifdef NETHERVOL_ACTIVE

#ifdef NETHERVOL_MARCH_PASS
uniform sampler3D cloud_shape3d;

// Density of the march volume, world position p. Smooth and low frequency on purpose: one Worley channel (about 45
// blocks across, half as tall) through a wide smoothstep, so the integrand has no feature near the step size. Ash above
// y 55 to 95, low banks below y 75 to 35 (both overlap the heights where players stand).
float nethervol_density(vec3 p, float tm) {
  float ph = tm * (6.2831853 / 180.0);
  vec3 q = p + 18.0 * vec3(sin(ph), 0.0, cos(ph));
  float n = textureLod(cloud_shape3d, vec3(q.x, 2.0 * q.y, q.z) * (14.0 / 2400.0), 0.0).g;
  float bank = smoothstep(0.15, 0.85, n);
  float h = p.y;
  return bank * NETHER_INTENSITY * (0.030 * smoothstep(55.0, 95.0, h) + 0.018 * (1.0 - smoothstep(35.0, 75.0, h)));
}

// In-scatter colour at height h: lava lit orange low (the underside of the ash), dark palette ash high. glow is 0 to 1
// near a lava lit surface.
vec3 nethervol_color(float h, float glow) {
  vec3 c = mix(nether_warm() * 2.4, nether_palette() * 0.6, smoothstep(50.0, 100.0, h));
  return (c + vec3(1.0, 0.48, 0.14) * (1.4 * glow)) * NETHER_INTENSITY;
}

// Lava lit weight of the surface behind a texel (same rule as nether_heat in the lighting pass).
float nethervol_heat(ivec2 px) {
  vec3 n;
  vec2 lm;
  vec3 albedo;
  float ao;
  int material;
  int flags;
  decode_gbuffer(texelFetch(colortex1, px, 0), texelFetch(colortex2, px, 0), n, lm, albedo, ao, material, flags);
  float heat = (flags & GB_FLAG_EMISSIVE) != 0 ? 1.0 : smoothstep(0.35, 0.95, lm.x);
  return (flags & (GB_FLAG_HAND | GB_FLAG_ENTITY)) != 0 ? 0.0 : heat * heat;
}

// rgb: in-scatter integrated from NETHERVOL_T0 to NETHERVOL_T1 along dir. a: optical depth over the same range. heat and
// tend (distance of the surface behind the texel) put extra light in the last 40 blocks in front of a lava lit surface.
vec4 nethervol_march(vec3 dir, float jit, float heat, float tend) {
  float tm = frameTimeCounter;
  float t_prev = NETHERVOL_T0;
  vec3 sc = vec3(0.0);
  float od = 0.0;
  for (int i = 0; i < NETHERVOL_STEPS; i++) {
    float f1 = (float(i) + 1.0) / float(NETHERVOL_STEPS);
    float t_next = NETHERVOL_T0 * pow(NETHERVOL_T1 / NETHERVOL_T0, f1);
    float dt = t_next - t_prev;
    float t = t_prev + dt * jit;
    vec3 p = cameraPosition + dir * t;
    float rho = nethervol_density(p, tm) * smoothstep(NETHERVOL_T0, NETHERVOL_T0 + 18.0, t);
    float glow = heat * smoothstep(tend - 40.0, tend, t) * step(t, tend);
    sc += exp(-od) * (rho * dt * 0.7) * nethervol_color(p.y, glow);
    od += rho * dt;
    t_prev = t_next;
  }
  return vec4(sc, od);
}
#else
uniform sampler2D colortex10;

// Four texel bilinear read of the reduced size march buffer. Depth never enters here: the caller scales by its own
// full size depth, so a depth edge cannot pull haze across it.
vec4 nethervol_fetch(ivec2 px) {
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 hs = textureSize(colortex10, 0);
  vec2 p = (vec2(px) + 0.5) / res * vec2(hs) - 0.5;
  ivec2 i0 = ivec2(floor(p));
  vec2 f = p - vec2(i0);
  vec4 a = texelFetch(colortex10, clamp(i0, ivec2(0), hs - 1), 0);
  vec4 b = texelFetch(colortex10, clamp(i0 + ivec2(1, 0), ivec2(0), hs - 1), 0);
  vec4 c = texelFetch(colortex10, clamp(i0 + ivec2(0, 1), ivec2(0), hs - 1), 0);
  vec4 d = texelFetch(colortex10, clamp(i0 + ivec2(1, 1), ivec2(0), hs - 1), 0);
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Scene times the transmittance plus the in-scatter, both scaled by the share g of the marched range that lies in front
// of this pixel (uniform density along the ray is the assumption). Sky pixels are not touched.
vec3 nethervol_apply(vec3 scene, ivec2 px) {
  float d = texelFetch(depthtex1, px, 0).r;
  if (d >= 1.0 || isEyeInWater != 0) {
    return scene;
  }
  float dist = length(view_pos_from_depth((vec2(px) + 0.5) / vec2(viewWidth, viewHeight), d));
  float g = saturate((dist - NETHERVOL_T0) / (NETHERVOL_T1 - NETHERVOL_T0));
  vec4 v = nethervol_fetch(px);
  return scene * exp(-v.a * g) + v.rgb * g;
}
#endif

#endif

#ifdef NETHER_EMBERS_ACTIVE

float ember_hash(vec2 c, float salt) {
  return fract(sin(dot(c, vec2(127.1, 311.7)) + salt * 74.7) * 43758.5453);
}

// One layer of embers in direction space (azimuth and elevation), so they stay put when the camera turns. n cells
// around the full circle. Each cell holds at most one ember, kept in the middle of the cell so no dot is cut at an edge.
// An ember rises, sways, fades in and out over life seconds, and turns from orange to dull red. It is hidden behind
// anything nearer than layer_dist. Nothing here is random per pixel: the picture is a function of direction and time.
vec3 ember_layer(vec3 dir, float scene_dist, float n, float layer_dist, float rise, float life, float salt, float tm) {
  float az = atan(dir.z, dir.x) * (n / 6.2831853);
  float el = asin(clamp(dir.y, -1.0, 1.0)) * (n / 6.2831853) - tm * rise;
  vec2 st = vec2(az, el);
  vec2 cell = floor(st);
  if (ember_hash(cell, salt) > 0.30) {
    return vec3(0.0);
  }
  float h1 = ember_hash(cell, salt + 1.0);
  float h2 = ember_hash(cell, salt + 2.0);
  float h3 = ember_hash(cell, salt + 3.0);
  float age = fract(tm / life + h3);
  float sway = 0.12 * sin(tm * (6.2831853 / 4.0) + h1 * 6.2831853);
  vec2 pos = vec2(0.3 + 0.4 * h1 + sway * 0.5, 0.3 + 0.4 * h2);
  vec2 dv = (fract(st) - pos) * (6.2831853 / n);
  float sigma = 0.0042 * (14.0 / layer_dist + 0.45);
  float dot_k = exp(-dot(dv, dv) / (sigma * sigma));
  float fade = smoothstep(0.0, 0.12, age) * (1.0 - age) * (1.0 - age);
  float flick = 0.75 + 0.25 * sin(tm * (6.2831853 / 0.8) + h2 * 40.0);
  vec3 col = mix(vec3(1.0, 0.55, 0.16), vec3(0.6, 0.10, 0.02), age);
  float vis = smoothstep(layer_dist - 2.0, layer_dist + 2.0, scene_dist);
  return col * (5.0 * dot_k * fade * flick * vis);
}

vec3 nether_embers(vec3 dir, float scene_dist) {
  float tm = frameTimeCounter;
  return ember_layer(dir, scene_dist, 36.0, 14.0, 0.25, 6.0, 0.0, tm) + ember_layer(dir, scene_dist, 54.0, 30.0, 0.5, 5.0, 11.0, tm);
}
#endif

#ifdef NETHER_SHIMMER_ACTIVE
#include "/include/gbuffer.glsl"

// Heat shimmer: a small moving pixel offset of the scene where the surface is lit by lava (block light). The offset is
// dropped when the source or the displaced pixel is sky or the hand or an entity, so empty sky never shimmers.
ivec2 nether_shimmer_px(ivec2 px) {
  if (isEyeInWater != 0 || texelFetch(depthtex1, px, 0).r >= 1.0) {
    return px;
  }
  vec3 n;
  vec2 lm;
  vec3 albedo;
  float ao;
  int material;
  int flags;
  decode_gbuffer(texelFetch(colortex1, px, 0), texelFetch(colortex2, px, 0), n, lm, albedo, ao, material, flags);
  float heat = (flags & GB_FLAG_EMISSIVE) != 0 ? 1.0 : smoothstep(0.5, 0.95, lm.x);
  if ((flags & (GB_FLAG_HAND | GB_FLAG_ENTITY)) != 0 || heat <= 0.0) {
    return px;
  }
  float tm = frameTimeCounter;
  vec2 q = vec2(px) * (1.0 / 40.0);
  float p1 = tm * (6.2831853 / 2.0);
  float p2 = tm * (6.2831853 / 3.0);
  vec2 off = vec2(sin(q.y * 7.0 + p1) + 0.6 * sin(q.y * 3.1 - p2), 0.4 * sin(q.x * 5.0 + p2)) * (1.6 * heat);
  ivec2 np = clamp(px + ivec2(floor(off + 0.5)), ivec2(0), ivec2(viewWidth, viewHeight) - 1);
  return texelFetch(depthtex1, np, 0).r >= 1.0 ? px : np;
}
#endif

#endif

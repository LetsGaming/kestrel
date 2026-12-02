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
  return (c + NETHER_LAVA_GLOW * (1.4 * glow)) * NETHER_INTENSITY;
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

// The ember field repeats every EMBER_PERIOD blocks, so the camera position stays small. The period is a whole number of
// cubes of both layers and divides the 30000 block steps by which Iris shifts cameraPosition.
#define EMBER_PERIOD 2000.0

float ember_hash(vec3 c, float salt) {
  return fract(sin(dot(c, vec3(127.1, 311.7, 74.7)) + salt * 74.7) * 43758.5453);
}

// World space embers. The air is cut into cubes of side cell_size blocks, and a cube holds at most one ember. The ray of the
// pixel walks the cubes (grid walk) up to steps cubes, so the embers sit at real positions: they pass by with parallax when the
// player moves, and near ones are big and far ones small. An ember rises inside its cube over life seconds, sways, fades in and
// out, and turns from orange to dull red. Embers behind scene geometry are hidden. The picture is a function of the world
// position, the view ray and time; nothing is random per pixel.
vec3 ember_layer(vec3 ro, vec3 rd, float scene_dist, float cell_size, int steps, float density, float radius, float life, float salt, float tm, float pix_ang) {
  vec3 inv = 1.0 / (abs(rd) + 1.0e-5) * sign(rd + vec3(1.0e-7));
  vec3 cell = floor(ro / cell_size);
  vec3 stp = sign(rd + vec3(1.0e-7));
  vec3 t_max = ((cell + max(stp, vec3(0.0))) * cell_size - ro) * inv;
  vec3 t_delta = abs(cell_size * inv);
  vec3 acc = vec3(0.0);
  float cells = EMBER_PERIOD / cell_size;
  for (int i = 0; i < steps; i++) {
    // The half keeps mod off the multiples of cells, where a rounded division would give cells instead of 0.
    vec3 key = mod(cell + 0.5, cells);
    if (ember_hash(key, salt) < density) {
      float h1 = ember_hash(key, salt + 1.0);
      float h2 = ember_hash(key, salt + 2.0);
      float h3 = ember_hash(key, salt + 3.0);
      float h4 = ember_hash(key, salt + 4.0);
      float age = fract(tm / life + h4);
      vec2 sway = 0.18 * cell_size * vec2(sin(tm * wrap_rate(1.1) + h1 * 6.2831853), sin(tm * wrap_rate(0.8) + h2 * 6.2831853));
      vec3 c = (cell + vec3(0.25 + 0.5 * h1, 0.1 + 0.75 * age, 0.25 + 0.5 * h3)) * cell_size;
      c.xz += sway * 0.35;
      vec3 w = c - ro;
      float tc = dot(w, rd);
      if (tc > 0.5 && tc < scene_dist) {
        float d2 = dot(w, w) - tc * tc;
        float r = radius * (0.7 + 0.6 * h2);
        float r_eff = max(r, tc * pix_ang * 0.75);
        float k = exp(-d2 / (r_eff * r_eff)) * (r * r) / (r_eff * r_eff);
        float halo = exp(-d2 / (16.0 * r_eff * r_eff)) * 0.06 * (r * r) / (r_eff * r_eff);
        float fade = smoothstep(0.0, 0.12, age) * (1.0 - age) * (1.0 - age);
        float flick = 0.75 + 0.25 * sin(tm * wrap_rate(7.85) + h2 * 40.0);
        vec3 col = mix(vec3(1.0, 0.55, 0.16), vec3(0.6, 0.10, 0.02), age);
        acc += col * ((k + halo) * 5.0 * fade * flick);
      }
    }
    float t_next = min(t_max.x, min(t_max.y, t_max.z));
    if (t_next > scene_dist) {
      break;
    }
    vec3 hit = vec3(t_max.x <= t_next ? 1.0 : 0.0, t_max.y <= t_next ? 1.0 : 0.0, t_max.z <= t_next ? 1.0 : 0.0);
    cell += hit * stp;
    t_max += hit * t_delta;
  }
  return acc;
}

vec3 nether_embers(vec3 dir, float scene_dist) {
  float tm = frameTimeCounter;
  vec3 ro = mod(cameraPosition, EMBER_PERIOD);
  float pix_ang = 2.0 / (gbufferProjection[1][1] * viewHeight);
  return ember_layer(ro, dir, scene_dist, 4.0, 8, 0.45, 0.05, 6.0, 0.0, tm, pix_ang)
       + ember_layer(ro, dir, scene_dist, 10.0, 6, 0.50, 0.12, 8.0, 11.0, tm, pix_ang);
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

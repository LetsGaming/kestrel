#ifndef INCLUDE_SKY
#define INCLUDE_SKY 1

#include "/include/uniforms.glsl"
#include "/include/math.glsl"
#include "/include/color.glsl"

// Moon disc luminance gain on the albedo (0 to 1). The disc is exposed at about 1.1 (maria) to 2.5 (highlands), above
// the bloom knee so it glows, and the tonemap maps that to display 0.77 and 0.92, so the surface contrast survives.
#define MOON_DISC_GAIN 3.6

#ifndef LOD_PATH
uniform int moonPhase;
#ifndef FW_TIME_DECLARED
#define FW_TIME_DECLARED 1
uniform float frameTimeCounter;
#endif
#endif

#if DIMENSION == 1 && (END_KEY_LIGHT == 2 || END_HERO_GLOW)
// Unit vector from the camera toward the main island, and the distance to it.
vec3 end_island_dir(out float dist) {
  vec3 v = vec3(0.0, 80.0, 0.0) - cameraPosition;
  dist = length(v);
  return v / max(dist, 1.0);
}
#endif

vec3 sun_dir_world() {
#if DIMENSION == 0
  return normalize(mat3(gbufferModelViewInverse) * sunPosition);
#elif DIMENSION == 1 && END_KEY_LIGHT == 2
  float idist;
  vec3 idir = end_island_dir(idist);
  return normalize(mix(normalize(vec3(-0.25, 0.75, 0.62)), idir, smoothstep(80.0, 250.0, idist)));
#elif DIMENSION == 1 && END_KEY_LIGHT
  return normalize(vec3(-0.25, 0.75, 0.62));
#else
  return normalize(vec3(0.35, 0.8, 0.45));
#endif
}

float day_factor() {
  return smoothstep(-0.12, 0.2, sun_dir_world().y);
}

// Weight of the low sun ground fill: 0 below a sun height of -0.04, 1 from 0.06 to 0.22, 0 from 0.5 up. Zero in rain and
// outside the Overworld, so noon, night and rain keep exactly their old light.
float lowsun_k() {
#if DIMENSION == 0
  float h = sun_dir_world().y;
  return smoothstep(-0.04, 0.06, h) * (1.0 - smoothstep(0.22, 0.5, h)) * (1.0 - rainStrength);
#else
  return 0.0;
#endif
}

// 1 in deep night, 0 once the sun is clearly up. Always 0 outside the Overworld.
float sky_night_amount() {
#if DIMENSION == 0
  return 1.0 - smoothstep(-0.14, 0.10, sun_dir_world().y);
#else
  return 0.0;
#endif
}

// moonPhase 0 is the full moon and 4 the new moon.
float moon_illumination() {
  return 0.5 + 0.5 * cos(float(moonPhase) * 0.78539816);
}

float moon_phase_scale() {
  return mix(0.6, 1.0, moon_illumination());
}

#if DIMENSION == -1
// fogColor arrives display encoded. Tier 0 keeps the biome color and lifts dark biomes to a luma floor.
vec3 nether_fog_flat() {
  vec3 c = srgb_to_linear(fogColor);
  float gain = min(0.015 / max(luma(c), 0.0001), 8.0);
  return c * max(gain, 1.0);
}

#if NETHER_ATMOSPHERE >= 1
// Biome palette for the haze. fogColor already blends the biomes, so no biome uniform is needed (and Voxy has none).
// Keeps 70 percent of the saturation and maps luma by a compressing curve: wastes about 0.04, soul sand valley 0.07,
// basalt deltas 0.12. Biomes whose fog is not red-led (soul sand, basalt, warped) are tilted 30 percent toward the
// ember hue at equal luma, so the haze has no teal or purple cast.
vec3 nether_palette() {
  vec3 c = srgb_to_linear(fogColor);
  float l = max(luma(c), 0.0001);
  c = mix(vec3(l), c, 0.70);
  float cold = 1.0 - saturate((c.r / max(max(c.g, c.b), 0.0001) - 1.0) * 2.0);
  c = mix(c, vec3(1.508, 0.905, 0.452) * luma(c), 0.3 * cold);
  return c * ((0.028 + 1.2 * l / (1.0 + 5.0 * l)) / l);
}

// Luma matched orange of the lava lit air.
vec3 nether_warm() {
  return vec3(1.508, 0.905, 0.452) * luma(nether_palette()) * 1.25;
}

// Mean height of a ray of length dist, clamped to the Nether column. Sky pixels use dist 192.
float nether_ray_y(float dy, float dist) {
  return clamp(cameraPosition.y + dy * min(dist, 96.0) * 0.5, 0.0, 128.0);
}

// Air colour of the far field along dir: cool palette high up, warm toward the lava level.
vec3 nether_air_color(vec3 dir, float dist) {
  float ym = nether_ray_y(dir.y, dist);
  return mix(nether_palette(), nether_warm(), 0.45 * (1.0 - smoothstep(28.0, 95.0, ym)));
}
#endif
#endif

vec3 sky_radiance(vec3 d) {
#if DIMENSION == -1
#if NETHER_ATMOSPHERE >= 1
  return nether_air_color(d, 192.0);
#else
  return nether_fog_flat();
#endif
#elif DIMENSION == 1
  float e = clamp(d.y, 0.0, 1.0);
  vec3 c = mix(vec3(0.06, 0.04, 0.10), vec3(0.015, 0.01, 0.03), sqrt(e));
#if END_SKY
  // Airglow hugging the horizon, a lilac lobe toward the key light, and a fade to dark below the horizon.
  float h = abs(d.y);
  c += vec3(0.05, 0.022, 0.075) * exp(-h * 7.0);
  float kl = max(dot(d, sun_dir_world()), 0.0);
  c += vec3(0.035, 0.018, 0.06) * (pow(kl, 6.0) * exp(-h * 2.0));
  c *= mix(1.0, 0.45, smoothstep(0.0, 0.7, -d.y));
#endif
#if END_HERO_GLOW
  // Glow over the main island, only once the camera is far from the origin. The shoulder keeps bloom from clipping it.
  float hf = smoothstep(300.0, 450.0, length(cameraPosition.xz));
  if (hf > 0.0) {
    float hdist;
    float hc = max(dot(d, end_island_dir(hdist)), 0.0);
    vec3 g = vec3(0.060, 0.030, 0.095) * pow(hc, 3.0) + vec3(0.16, 0.09, 0.24) * pow(hc, 40.0);
    c += g * (hf / (1.0 + 6.0 * luma(g)));
  }
#endif
#if END_FOG > 0
  float vt = (1.0 - smoothstep(0.0, 36.0, cameraPosition.y));
  c *= mix(vec3(1.0), vec3(0.60, 0.58, 1.05), 0.7 * vt);
#endif
  return c;
#else
  vec3 s = sun_dir_world();
  float sy = s.y;
  float day = smoothstep(-0.18, 0.18, sy);
  float sun_up = smoothstep(-0.05, 0.5, sy);
  float tw = smoothstep(-0.20, -0.02, sy) * (1.0 - smoothstep(0.05, 0.4, sy)) * mix(1.0, 0.35, sky_night_amount());
  float e = clamp(d.y, 0.0, 1.0);
  float hz = exp(-e * 3.4);

  vec3 zen = vec3(0.07, 0.20, 0.66) * mix(0.30, 1.0, sun_up);
  vec3 hor = vec3(0.58, 0.70, 0.90) * mix(0.35, 1.0, sun_up);
  vec3 day_c = mix(zen, hor, hz);

  float night_gain = NIGHT_BRIGHTNESS * mix(0.7, 1.0, moon_illumination());
  vec3 night_c = mix(vec3(0.005, 0.009, 0.022), vec3(0.016, 0.026, 0.052), hz) * night_gain;

  vec3 c = mix(night_c, day_c, day);

  vec2 hd = d.xz;
  vec2 hs = s.xz;
  float az = dot(hd, hs) * inversesqrt(max(dot(hd, hd) * dot(hs, hs), 0.000001));
  float az01 = az * 0.5 + 0.5;
  float az2 = mix(0.3, 1.0, az01 * az01);
  // The cool end of the twilight ramp turns from violet to blue as the night deepens, so the night horizon haze and its
  // reflection in water do not read purple.
  vec3 cool_c = mix(vec3(0.30, 0.28, 0.55), vec3(0.15, 0.27, 0.60), sky_night_amount());
  vec3 tw_col = mix(cool_c, vec3(1.0, 0.46, 0.18), az2 * smoothstep(-0.14, -0.02, sy));
  float hlen = smoothstep(0.0, 0.35, length(hd));
  c += tw_col * (tw * hz * hlen * (0.15 + 0.85 * az2) * 0.55);

  // Luma preserving pull toward orange for the lower sky at a low sun, in every azimuth. The day factor keeps it off at night.
  float sw = SUNSET_WARMTH * day * smoothstep(-0.10, 0.04, sy) * (1.0 - smoothstep(0.20, 0.42, sy));
  float wt = saturate(sw * exp(-e * 2.4) * mix(0.55, 1.0, az01 * az01) * 2.0);
  c = mix(c, vec3(1.508, 0.905, 0.452) * luma(c), wt);

  float cs = max(dot(d, s), 0.0);
  float mie = pow(cs, 12.0) * 0.18 + pow(cs, 120.0) * 0.5;
  c += vec3(1.0, 0.82, 0.55) * (mie * smoothstep(-0.02, 0.15, sy));

#if RAIN_SKY_TINT > 0
  float rk = rainStrength;
  float dk = rk * (0.3 + 0.7 * day);
#if RAIN_SKY_TINT == 1
  vec3 rc = vec3(luma(c)) * vec3(0.88, 0.95, 1.05) * mix(1.0, 0.62, dk);
  return mix(c, rc, saturate(rk * 0.85));
#else
  vec3 rc = vec3(luma(c)) * vec3(0.86, 0.94, 1.08) * mix(1.0, 0.42, dk);
  return mix(c, rc, saturate(rk * 1.0));
#endif
#else
  return mix(c, vec3(luma(c) * 0.9), rainStrength * 0.7);
#endif
#endif
}

float sky_hash(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.yzx + 33.33);
  return fract((p.x + p.y) * p.z);
}

// Angle of one screen pixel in radians, so star points keep a pixel size at any resolution and field of view.
float sky_px_angle() {
#ifndef LOD_PATH
  return 2.0 / (max(gbufferProjection[1][1], 0.5) * max(viewHeight, 1.0));
#else
  return 0.0009;
#endif
}

// Round gaussian star points of about 1.5 to 2.5 px across with a wide brightness spread and a slow twinkle.
// Cells are 1/120 rad; the sigma is capped so a point never reaches the cell border.
vec3 sky_stars(vec3 d) {
#if (DIMENSION == 0 && SKY_STARS) || (DIMENSION == 1 && END_STARS)
#if DIMENSION == 0
  float vis = sky_night_amount() * (1.0 - rainStrength) * smoothstep(0.0, 0.08, d.y);
  if (vis <= 0.001) {
    return vec3(0.0);
  }
  float a = sunAngle * 6.2831853;
  float ca = cos(a);
  float sa = sin(a);
  vec3 r = vec3(d.x * ca - d.y * sa, d.x * sa + d.y * ca, d.z);
  float bn = dot(r, vec3(0.30305, 0.80812, 0.50508));
  float band = exp(-(bn * bn) * 9.0);
  vec3 col = vec3(0.0);
  if (band > 0.02) {
    float mwn = 0.5 + 0.25 * sin(r.x * 17.0 + 2.0 * sin(r.z * 11.0)) + 0.25 * sin(r.z * 29.0 - r.y * 13.0);
    col = vec3(0.80, 0.88, 1.0) * (0.004 * band * (0.5 + mwn));
  }
  vec3 p = r * 120.0;
  vec3 id = floor(p);
  float h = sky_hash(id);
  float th = 0.965 - 0.02 * band;
#else
  float vis = 1.0;
  float band = 0.0;
  vec3 col = vec3(0.0);
  vec3 p = d * 120.0;
  vec3 id = floor(p);
  float h = sky_hash(id);
  float th = 0.972;
#endif
  if (h >= th) {
    float u = clamp((h - th) / (1.0 - th), 0.0, 1.0);
    float m = pow(u, 5.0);
    vec3 jitter = vec3(sky_hash(id + 17.1), sky_hash(id + 43.7), sky_hash(id + 71.3)) - 0.5;
    vec3 ctr = id + 0.5 + jitter * 0.3;
    vec3 dp = p - ctr;
    float sigma = min(sky_px_angle() * 120.0 * mix(0.65, 1.05, m), 0.11);
    float star = max(exp(-dot(dp, dp) / (2.0 * sigma * sigma)) - 0.01, 0.0);
    float tw = 1.0;
#ifndef LOD_PATH
    float ph = 6.28 * sky_hash(id + 29.9);
    float amp = 1.0 + 0.6 * (1.0 - clamp(d.y, 0.0, 1.0));
    tw = 1.0 - amp * (0.09 * sin(frameTimeCounter * 2.1 + ph) + 0.06 * sin(frameTimeCounter * 4.7 + ph * 1.7));
#endif
#if DIMENSION == 0
    vec3 tint = mix(vec3(1.0, 0.80, 0.65), vec3(0.70, 0.80, 1.0), sky_hash(id + 5.5));
    col += tint * (star * (0.10 + 0.90 * m) * 3.5 * tw);
#else
#if END_STARS == 2
    float ct = sky_hash(id + 5.5);
    vec3 tint = ct < 0.5 ? mix(vec3(1.0, 0.80, 0.60), vec3(0.95, 0.93, 1.0), ct * 2.0)
                         : mix(vec3(0.95, 0.93, 1.0), vec3(0.72, 0.84, 1.0), ct * 2.0 - 1.0);
    float bright = step(0.82, sky_hash(id + 91.3));
    float gain = 2.2 * (1.0 + 3.5 * bright);
    float bstar = bright > 0.5 ? max(exp(-dot(dp, dp) / (2.0 * sigma * sigma * 1.56)) - 0.01, 0.0) : star;
    col += tint * (bstar * (0.10 + 0.90 * m) * gain * tw);
#else
    vec3 tint = mix(vec3(0.80, 0.62, 1.0), vec3(0.80, 0.92, 1.0), sky_hash(id + 5.5));
    col += tint * (star * (0.10 + 0.90 * m) * 2.2 * tw);
#endif
#endif
  }
  return col * vis;
#else
  return vec3(0.0);
#endif
}

// Stable disc frame for the moon. The sky turns about the world z axis, so z is the natural helper; the x axis takes
// over when the moon direction gets close to z, which keeps the cross product away from zero.
void moon_basis(vec3 m, out vec3 u, out vec3 v) {
  vec3 helper = abs(m.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
  u = normalize(cross(m, helper));
  v = cross(m, u);
}

// Moon surface albedo in disc plane coordinates q (unit radius). Highlands with fine grain, dark maria from a smooth
// low frequency mask, and craters from a jittered grid with a dark floor and a bright rim. Computed in float for the
// few hundred pixels of the disc only; the pack does not bind textures/moon_phases.png.
float moon_hash(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float moon_vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = moon_hash(i);
  float b = moon_hash(i + vec2(1.0, 0.0));
  float c = moon_hash(i + vec2(0.0, 1.0));
  float d = moon_hash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float moon_craters(vec2 q, float scale, float seed) {
  vec2 g = q * scale;
  vec2 cell = floor(g);
  float acc = 0.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 c = cell + vec2(float(i), float(j));
      vec2 jit = vec2(moon_hash(c + seed), moon_hash(c + seed + 17.3));
      float keep = step(0.45, moon_hash(c + seed + 41.9));
      float r = mix(0.18, 0.42, moon_hash(c + seed + 73.1));
      float dd = length(g - (c + 0.2 + 0.6 * jit)) / r;
      acc += keep * ((1.0 - smoothstep(0.55, 1.0, dd)) * -0.18 + (smoothstep(0.8, 1.0, dd) - smoothstep(1.0, 1.3, dd)) * 0.07);
    }
  }
  return acc;
}

float moon_albedo(vec2 q) {
  float a = 0.66;
  a += 0.16 * (moon_vnoise(q * 2.3 + 8.0) - 0.5);
  a += 0.10 * (moon_vnoise(q * 9.0 + 3.0) - 0.5);
  float mare_n = moon_vnoise(q * 1.45 + vec2(31.0, 17.0)) * 0.75 + 0.25 * moon_vnoise(q * 3.1 + 5.0);
  a -= 0.34 * smoothstep(0.50, 0.66, mare_n);
  a += moon_craters(q, 4.5, 0.0) + 0.7 * moon_craters(q, 11.0, 9.7);
  return clamp(a, 0.05, 1.0);
}

// Share of the sky treated as veiled, from rain and the cloud amount option. It widens and dims the moon halo.
float moon_veil() {
  return saturate(rainStrength + 0.12 * float(CLOUDS_AMOUNT));
}

// Sun disc with limb darkening, moon disc with phase, their glows and the stars; added on top of sky_radiance for sky pixels.
vec3 sun_disk(vec3 d) {
#if DIMENSION == 0
  vec3 s = sun_dir_world();
  float rad = 0.040 * SUN_AND_MOON_SIZE;
  float moon_rad = 0.034 * SUN_AND_MOON_SIZE;
  float r2 = 0.5 * rad * rad;
  float mr2 = 0.5 * moon_rad * moon_rad;
  float vis = 1.0 - rainStrength * 0.9;

  // Zero below: the smoothstep factor at the end is exactly 0 and the other factors are finite.
  vec3 sun_out = vec3(0.0);
  if (s.y > -0.05) {
    float xs = max(1.0 - dot(d, s), 0.0);
    float srr2 = xs / r2;
    float srr = sqrt(srr2);
    float sun_edge = 1.0 - smoothstep(0.82, 1.0, srr2);
    float sun_mu = sqrt(max(1.0 - srr2, 0.0));
    float sun = sun_edge * (1.0 - 0.45 * (1.0 - sun_mu));
    float sun_glow = 0.55 * exp(-srr * 1.9) + 0.10 / (1.0 + 0.5 * srr2);
    vec3 sun_c = mix(vec3(1.0, 0.50, 0.20), vec3(1.0, 0.92, 0.78), smoothstep(0.0, 0.35, s.y));
    sun_out = sun_c * (sun * 14.0 + sun_glow) * smoothstep(-0.05, 0.05, s.y);
  }

  vec3 m = -s;
  // Both moon terms are exactly 0 for m.y <= -0.2 (vis_m and the side smoothstep). DEBUG_VIEW 15 returns from inside the block.
  vec3 moon_out = vec3(0.0);
#if DEBUG_VIEW != 15
  if (m.y > -0.2)
#endif
  {
    float xm = max(1.0 - dot(d, m), 0.0);
    float mrr2 = xm / mr2;
    float mrr = sqrt(mrr2);
    float disc = 1.0 - smoothstep(0.86, 1.0, mrr2);
    float illum = moon_illumination();
    float veil = moon_veil();
    // Scattering halo as three Lorentzian terms: core, wide veil and a faint atmospheric glow. All have long smooth tails without a cut off, so
    // the glow merges into the sky gradient with no ring. r is in moon radii.
    float core_s = mix(1.8, 2.8, veil);
    float wide_s = mix(8.0, 12.0, veil);
    float air_s = mix(25.0, 35.0, veil);
    float moon_glow = (0.28 * pow(1.0 + mrr2 / (core_s * core_s), -1.5)
        + 0.05 * pow(1.0 + mrr2 / (wide_s * wide_s), -1.2) * mix(1.0, 1.4, veil)
        + 0.008 * pow(1.0 + mrr2 / (air_s * air_s), -1.0)) * mix(1.0, 0.75, veil) * illum;
    // Warm near the disc, cool far away.
    vec3 halo_c = mix(vec3(0.74, 0.86, 1.0), vec3(1.0, 0.93, 0.82), exp(-mrr * 0.22));
    // Faint ring at 22 degrees (1 - cos is 0.0735), only when the air is veiled.
    float rz = (xm - 0.0735) / 0.014;
    float ring = exp(-rz * rz) * 0.010 * smoothstep(0.1, 0.5, veil) * illum;
    float moon_side = 0.01 * illum * sky_night_amount() * pow(max(dot(d, m), 0.0), 8.0);
    vec3 moon_surface = vec3(0.0);
    if (disc > 0.0) {
      vec3 u;
      vec3 v;
      moon_basis(m, u, v);
      vec3 o = d - m * dot(d, m);
      vec2 q = vec2(dot(o, u), dot(o, v)) / moon_rad;
      float zq = sqrt(max(1.0 - dot(q, q), 0.0));
      float alb = moon_albedo(q);
#if DEBUG_VIEW == 15
      bool bad = !(alb >= 0.0 && alb <= 1.0);
      return disc > 0.5 ? (bad ? vec3(1.0, 0.0, 1.0) : vec3(alb)) : vec3(0.0);
#endif
      // The bright limb points toward the horizon where the sun is; moonPhase picks the side and the thickness.
      vec2 gp = vec2(-u.y, -v.y);
      gp = dot(gp, gp) > 0.0004 ? normalize(gp) : vec2(1.0, 0.0);
      float ph = float(moonPhase) * 0.78539816;
      vec3 ldir = vec3(gp * sin(ph), cos(ph));
#if MOON_SHADING == 1
      float ndl = dot(vec3(q, zq), ldir) / (ldir.z < 0.0 ? max(sqrt(1.0 - ldir.z * ldir.z), 0.5) : 1.0);
      float lit = smoothstep(-0.10, 0.35, ndl);
      float shade = lit * (0.85 + 0.15 * saturate(ndl)) * mix(mix(1.0, 0.45, saturate(ldir.z)), 1.0, pow(zq, 0.7));
      float shine = 0.02 + 0.06 * (1.0 - illum);
      float alb_r = clamp(0.62 + (alb - 0.62) * 1.25, 0.04, 1.0);
      vec3 warm = vec3(1.0, 0.96, 0.89);
      moon_surface = disc * alb_r * (warm * shade + vec3(0.85, 0.92, 1.0) * (shine * (1.0 - lit) * mix(0.8, 1.0, zq)));
#else
      float lit = smoothstep(-0.05, 0.12, dot(vec3(q, zq), ldir));
      // Earthshine on the unlit part, strongest at the new moon.
      float shine = 0.012 + 0.045 * (1.0 - illum);
      vec3 warm = vec3(1.0, 0.96, 0.89);
      moon_surface = disc * alb * (warm * (lit * (0.95 + 0.14 * (1.0 - zq) * (1.0 - zq))) + vec3(0.85, 0.92, 1.0) * (shine * (1.0 - lit)));
#endif
    }
    float vis_m = smoothstep(-0.05, 0.05, m.y);
    moon_out = moon_surface * (MOON_DISC_GAIN * vis_m)
        + halo_c * ((moon_glow + ring) * vis_m)
        + vec3(0.35, 0.45, 0.65) * (moon_side * smoothstep(-0.2, 0.05, m.y));
  }

  return (sun_out + moon_out) * vis + sky_stars(d);
#elif DIMENSION == 1 && END_STARS
  return sky_stars(d);
#else
  return vec3(0.0);
#endif
}

#endif

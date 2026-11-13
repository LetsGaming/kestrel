#ifndef INCLUDE_SKY
#define INCLUDE_SKY 1

#include "/include/uniforms.glsl"
#include "/include/math.glsl"

#ifndef LOD_PATH
uniform int moonPhase;
uniform float frameTimeCounter;
#endif

vec3 sun_dir_world() {
#if DIMENSION == 0
  return normalize(mat3(gbufferModelViewInverse) * sunPosition);
#else
  return normalize(vec3(0.35, 0.8, 0.45));
#endif
}

float day_factor() {
  return smoothstep(-0.12, 0.2, sun_dir_world().y);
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

vec3 sky_radiance(vec3 d) {
#if DIMENSION == -1
  return fogColor * 0.6;
#elif DIMENSION == 1
  float e = clamp(d.y, 0.0, 1.0);
  return mix(vec3(0.06, 0.04, 0.10), vec3(0.015, 0.01, 0.03), sqrt(e));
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
  vec3 tw_col = mix(vec3(0.30, 0.28, 0.55), vec3(1.0, 0.46, 0.18), az2 * smoothstep(-0.14, -0.02, sy));
  float hlen = smoothstep(0.0, 0.35, length(hd));
  c += tw_col * (tw * hz * hlen * (0.15 + 0.85 * az2) * 0.55);

  // Luma preserving pull toward orange for the lower sky at a low sun, in every azimuth. The day factor keeps it off at night.
  float sw = SUNSET_WARMTH * day * smoothstep(-0.10, 0.04, sy) * (1.0 - smoothstep(0.20, 0.42, sy));
  float wt = saturate(sw * exp(-e * 2.4) * mix(0.55, 1.0, az01 * az01) * 2.0);
  c = mix(c, vec3(1.508, 0.905, 0.452) * luma(c), wt);

  float cs = max(dot(d, s), 0.0);
  float mie = pow(cs, 12.0) * 0.18 + pow(cs, 120.0) * 0.5;
  c += vec3(1.0, 0.82, 0.55) * (mie * smoothstep(-0.02, 0.15, sy));

  return mix(c, vec3(luma(c) * 0.9), rainStrength * 0.7);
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
#if DIMENSION == 0 && SKY_STARS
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
    vec3 tint = mix(vec3(1.0, 0.80, 0.65), vec3(0.70, 0.80, 1.0), sky_hash(id + 5.5));
    col += tint * (star * (0.10 + 0.90 * m) * 3.5 * tw);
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

  float xs = max(1.0 - dot(d, s), 0.0);
  float srr2 = xs / r2;
  float srr = sqrt(srr2);
  float sun_edge = 1.0 - smoothstep(0.82, 1.0, srr2);
  float sun_mu = sqrt(max(1.0 - srr2, 0.0));
  float sun = sun_edge * (1.0 - 0.45 * (1.0 - sun_mu));
  float sun_glow = 0.55 * exp(-srr * 1.9) + 0.10 / (1.0 + 0.5 * srr2);
  vec3 sun_c = mix(vec3(1.0, 0.50, 0.20), vec3(1.0, 0.92, 0.78), smoothstep(0.0, 0.35, s.y));
  vec3 sun_out = sun_c * (sun * 14.0 + sun_glow) * smoothstep(-0.05, 0.05, s.y);

  vec3 m = -s;
  float xm = max(1.0 - dot(d, m), 0.0);
  float mrr2 = xm / mr2;
  float mrr = sqrt(mrr2);
  float disc = 1.0 - smoothstep(0.86, 1.0, mrr2);
  float illum = moon_illumination();
  float veil = moon_veil();
  float halo_k = mix(2.0, 1.2, veil);
  float wide_k = mix(0.45, 0.20, veil);
  float moon_glow = (0.085 * exp(-mrr * halo_k) + 0.022 * exp(-mrr * wide_k) * mix(1.0, 1.4, veil)) * mix(1.0, 0.75, veil) * illum;
  // Faint ring at 22 degrees (1 - cos is 0.0735), only when the air is veiled.
  float rz = (xm - 0.0735) / 0.014;
  float ring = exp(-rz * rz) * 0.010 * smoothstep(0.1, 0.5, veil) * illum;
  float moon_side = 0.01 * illum * sky_night_amount() * pow(max(dot(d, m), 0.0), 8.0);
  float surface = 0.0;
  if (disc > 0.0) {
    vec3 u;
    vec3 v;
    moon_basis(m, u, v);
    vec3 o = d - m * dot(d, m);
    vec2 q = vec2(dot(o, u), dot(o, v)) / moon_rad;
    float zq = sqrt(max(1.0 - dot(q, q), 0.0));
    float ph = float(moonPhase) * 0.78539816;
    vec3 ldir = vec3(sin(ph), 0.0, cos(ph));
    float lit = smoothstep(-0.08, 0.14, dot(vec3(q, zq), ldir));
    float mare = 0.5 + 0.5 * sin(q.x * 3.1 + 1.3) * sin(q.y * 2.7 - 0.4) + 0.25 * sin(q.x * 7.3 + q.y * 5.1);
    surface = disc * (0.05 + 0.95 * lit) * (0.7 + 0.3 * zq) * (1.0 - 0.14 * saturate(mare));
  }
  vec3 moon_out = vec3(0.80, 0.88, 1.0) * (surface * 1.4 + moon_glow + ring) * smoothstep(-0.05, 0.05, m.y)
      + vec3(0.35, 0.45, 0.65) * (moon_side * smoothstep(-0.2, 0.05, m.y));

  return (sun_out + moon_out) * vis + sky_stars(d);
#else
  return vec3(0.0);
#endif
}

#endif

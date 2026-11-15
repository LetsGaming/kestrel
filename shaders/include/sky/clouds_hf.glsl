#ifndef INCLUDE_CLOUDS_HF
#define INCLUDE_CLOUDS_HF

// Height-field cloud deck (clouds v11, docs/research/CLOUDS_V11_DIRECTION.md). A deck is a base surface and a top surface over the
// world. The ray crosses the curved slab (cloud_span) and is cut into fixed segments (no jitter, nothing random in a pixel: no
// grain, no history). At both ends of a segment the signed distance to the nearer surface is known (positive between base and
// top); the length of ray inside the cloud comes from the linear crossing of that distance, so it changes smoothly with the ray
// and with the surface (a midpoint test would only resolve the edge to the step length and draw the depth planes as plates). The
// length gives the optical depth (Beer-Lambert). Light comes from the form: three taps toward the light from the entry point
// (the surface the viewer sees) give the shadow, the height inside the cloud gives top bright and base dark, thickness above the
// entry point lets light through thin parts (bright) and not through thick ones (dark underside), thin edges get the silver
// lining. Needs the coverage function and the texture fetch of clouds.glsl.

// ---------------------------------------------------------------------------------------------------------------------
// Tuning constants. Lengths are in blocks. The sizes are chosen for a viewer 50 to 150 blocks under the base: lobes of about 130
// and 55 blocks, masses of 250 to 900 blocks.
// ---------------------------------------------------------------------------------------------------------------------

// World size of one tile of the lobe texture (6 cells of billow lobes per tile, 14 for the second octave) and of the detail
// texture (8, 16 and 32 cells).
const float CLOUD_HF_TILE_LOBE = 800.0;
const float CLOUD_HF_TILE_DETAIL = 160.0;
// Mean base above the bottom of the slab. The base hangs down to the slab bottom under the lobes (hanging lobes give the underside
// its structure).
const float CLOUD_HF_BASE_OFFSET = 24.0;
// Top height as a share of the slab thickness for thin flat types, cumulus and towering types.
const vec3 CLOUD_HF_HMAX = vec3(0.18, 0.40, 0.70);
// Erosion of the top surface by the detail texture (share of the slab thickness) and the lobe weights.
const float CLOUD_HF_EROSION = 0.15;
const vec2 CLOUD_HF_LOBE_W = vec2(0.62, 0.38);
// Extinction per block at full density, the share of it used for the sun taps, the sun tap distances and the length each tap
// stands for, and the half width of the soft inside test of a tap.
const float CLOUD_HF_SIGMA = 0.07;
const float CLOUD_HF_LIGHT_SIGMA = 0.8;
const vec3 CLOUD_HF_TAP_AT = vec3(18.0, 55.0, 140.0);
const vec3 CLOUD_HF_TAP_LEN = vec3(36.0, 74.0, 170.0);
const float CLOUD_HF_TAP_EDGE = 8.0;
// Share of the sun light that diffuses through the cloud to its underside (scaled by the thickness above), and the share of the
// sky luminance that a cloud body keeps at night (so the bodies never turn into black cutouts).
const float CLOUD_HF_UNDER = 0.5;
const float CLOUD_HF_NIGHT_FLOOR = 0.5;
// Segments through the slab (the same for every ray: a count that depends on the elevation changes in integer jumps and draws
// bands) and sun taps per tier.
#if CLOUD_QUALITY >= 2
const int CLOUD_HF_STEPS = 28;
const int CLOUD_HF_TAPS = 3;
#else
const int CLOUD_HF_STEPS = 20;
const int CLOUD_HF_TAPS = 2;
#endif

// Surfaces at world xz. x is the base altitude, y the top altitude (top at or under the base means no cloud), z a density factor
// (the detail makes some parts thinner), w the coverage. lod 0 skips the third coverage octave and the detail (taps that only
// need the rough shape). fp is the world size of one pixel at the sample (the fine octaves fade out with it).
vec4 cloud_hf_surface(vec2 xz, float t, float fp, int lod, vec2 sl) {
  vec4 cv = cloud_hf_cov(xz, t, lod);
  if (cv.x <= 0.004) {
    return vec4(0.0, -1.0, 0.0, 0.0);
  }
  vec2 ql = CLOUD_R15 * (xz + cloud_wind(t));
  vec4 lb = cloud_hf_fetch(cloud_hf_shape, ql / CLOUD_HF_TILE_LOBE);
  float fd = 1.0 - smoothstep(15.0, 70.0, fp);
  float lobes = CLOUD_HF_LOBE_W.x * lb.r + CLOUD_HF_LOBE_W.y * mix(0.5, lb.g, fd);
  float crease = mix(1.0, 0.5 + 0.5 * lb.b, fd * 0.8);
  float tall = smoothstep(0.55, 0.9, cv.y);
  float flat_k = 1.0 - smoothstep(0.15, 0.45, cv.y);
  float hmax = mix(mix(CLOUD_HF_HMAX.y, CLOUD_HF_HMAX.z, tall), CLOUD_HF_HMAX.x, flat_k);
  hmax = mix(hmax, 0.30, cv.z);
  float dome = pow(cv.w, 0.75);
  float hh = sl.y * hmax * dome * (0.30 + 0.70 * lobes) * crease;
  float rho = 0.85;
  if (lod > 0) {
    vec4 dt = cloud_hf_fetch(cloud_hf_detail, ql / CLOUD_HF_TILE_DETAIL);
    float fd2 = 1.0 - smoothstep(5.0, 30.0, fp);
    float er = mix(0.5, 0.6 * dt.r + 0.4 * dt.g, fd2);
    hh -= sl.y * CLOUD_HF_EROSION * (1.0 - er) * (0.4 + 0.6 * cv.w);
    rho = mix(0.85, mix(0.6, 1.0, dt.b), fd2);
  }
  hh = max(hh, 0.0);
  float base = sl.x + CLOUD_HF_BASE_OFFSET * (1.0 - lb.r * dome);
  return vec4(base, base + hh, rho, cv.x);
}

// Signed distance in blocks from a world position to the nearer surface, positive between base and top (clamped to 60, and
// negative with a large value in clear air so a crossing is found near the surface). info returns the base, the top, the density
// factor and the altitude.
float cloud_hf_dist(vec3 p, float t, float fp, int lod, vec2 sl, out vec4 info) {
  float alt = cloud_alt(p);
  info = vec4(0.0, 0.0, 0.0, alt);
  if (alt < sl.x - 40.0 || alt > sl.x + sl.y + 40.0) {
    return -100.0;
  }
  vec4 s = cloud_hf_surface(p.xz, t, fp, lod, sl);
  if (s.y <= s.x) {
    return -50.0;
  }
  info = vec4(s.x, s.y, s.z, alt);
  return clamp(min(s.y - alt, alt - s.x), -60.0, 60.0);
}

// Returns premultiplied cloud color in rgb and the transmittance in a (1 means no cloud), like cloud_main. sky is
// sky_radiance(dir) with the horizon haze.
vec4 cloud_hf_main(vec3 dir, vec3 sky) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float t0;
  float t1;
  if (!cloud_span(dir, t0, t1)) {
    return none;
  }
  vec2 sl = cloud_slab();
  float time = frameTimeCounter;
  const int n = CLOUD_HF_STEPS;
  float dt = (t1 - t0) / float(n);
  float tau = 0.0;
  float wsum = 0.0;
  float tsum = 0.0;
  float t_in = -1.0;
  vec4 info = vec4(0.0);
  vec4 info_prev = vec4(0.0);
  float d_prev = -100.0;
  for (int i = 0; i <= n; i++) {
    float tt = t0 + float(i) * dt;
    vec3 p = cameraPosition + dir * tt;
    float fp = tt * CLOUD_PIXEL_ANGLE;
    float d = cloud_hf_dist(p, time, fp, 1, sl, info);
    if (i > 0) {
      bool in_a = d_prev > 0.0;
      bool in_b = d > 0.0;
      float f = 0.0;
      if (in_a && in_b) {
        f = 1.0;
      } else if (in_a) {
        f = d_prev / (d_prev - d);
      } else if (in_b) {
        f = d / (d - d_prev);
      }
      if (f > 0.0) {
        float len = f * dt;
        float tm = tt - 0.5 * dt;
        if (t0 <= 0.0) {
          len *= smoothstep(0.0, 24.0, tm);
        }
        float rho = max(info_prev.z, info.z);
        tau += CLOUD_HF_SIGMA * rho * len;
        wsum += len;
        tsum += len * tm;
        if (t_in < 0.0) {
          t_in = in_a ? tt - dt : tt - f * dt;
        }
      }
    }
    d_prev = d;
    info_prev = info;
  }
  if (wsum < 1.0 || tau < 0.01) {
    return none;
  }
  float tc = tsum / wsum;
  float tin = max(t_in, 0.0);
  float fpe = tin * CLOUD_PIXEL_ANGLE;
  // The height inside the cloud and the thickness above come from the surfaces at the exact entry point (3 blocks into the
  // cloud) and the exact centroid, not from the sample positions: those jump with the segment index and would draw plates.
  vec4 inf_e;
  cloud_hf_dist(cameraPosition + dir * (tin + 3.0), time, fpe, 1, sl, inf_e);
  float hf_in = saturate((inf_e.w - inf_e.x) / max(inf_e.y - inf_e.x, 1.0));
  float up_in = max(inf_e.y - inf_e.w, 0.0);
  vec4 inf_c;
  cloud_hf_dist(cameraPosition + dir * tc, time, tc * CLOUD_PIXEL_ANGLE, 1, sl, inf_c);
  float hf_c = inf_c.y > inf_c.x ? saturate((inf_c.w - inf_c.x) / max(inf_c.y - inf_c.x, 1.0)) : hf_in;
  float hf = mix(hf_in, hf_c, 0.5);
  vec3 pe = cameraPosition + dir * (tin + 10.0);

  vec3 ld;
  vec3 sun_c;
  bool is_day = cloud_light(ld, sun_c);
  float tau_sun = 0.0;
  for (int k = 0; k < CLOUD_HF_TAPS; k++) {
    float dq = cloud_hf_dist(pe + ld * CLOUD_HF_TAP_AT[k], time, fpe, 0, sl, info);
    tau_sun += CLOUD_HF_SIGMA * CLOUD_HF_LIGHT_SIGMA * smoothstep(-CLOUD_HF_TAP_EDGE, CLOUD_HF_TAP_EDGE, dq) * CLOUD_HF_TAP_LEN[k];
  }
  float tau_up = CLOUD_HF_SIGMA * 0.85 * up_in;

  float cosl = dot(dir, ld);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y) * (1.0 - cloud_rain() * 0.9);
  float powder_k = 1.0 - smoothstep(0.6, 0.95, cosl);
  vec4 phv = vec4(cloud_phase(cosl, 1.0), cloud_phase(cosl, 0.5), cloud_phase(cosl, 0.25), 0.0);
  const vec3 EXT = vec3(0.96, 1.0, 1.06);
  vec3 ls = vec3(0.0);
  float a_k = 1.0;
  float b_k = 1.0;
  for (int o = 0; o < 3; o++) {
    float pwd = o == 0 ? mix(1.0, 1.0 - exp(-2.0 * tau), 0.5 * powder_k) : 1.0;
    ls += a_k * phv[o] * pwd * exp(-b_k * tau_sun * EXT);
    a_k *= 0.5;
    b_k *= CLOUD_MS_ATTEN;
  }
  float thin = 1.0 - smoothstep(0.1, 2.5, tau);
  vec3 rim = sun_c * (CLOUD_RIM * min(phv.x, 8.0) * thin * exp(-0.3 * tau_sun));
  vec3 deep = sun_c * (0.05 * exp(-0.1 * tau_sun));
  vec3 under = sun_c * (CLOUD_HF_UNDER * exp(-0.25 * tau_up) * (0.5 + 0.5 * min(phv.y, 2.0)));

  float day = smoothstep(-0.12, 0.2, sun_dir_world().y);
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb_sky = mix(vec3(luma(sky_up)), sky_up, 0.9);
  vec3 amb_top = amb_sky * mix(1.0, 0.55, cloud_rain()) + 0.004;
  vec3 amb_low = amb_top;
  vec3 ground = vec3(0.0);
  if (is_day) {
    vec3 side = sky_radiance(normalize(vec3(ld.x, 0.12, ld.z)));
    amb_low = mix(amb_sky, side, CLOUD_SUNSET_BASE * (1.0 - smoothstep(0.1, 0.5, ld.y)) * day) * mix(1.0, 0.55, cloud_rain()) + 0.004;
    ground = vec3(0.22, 0.24, 0.20) * sun_c * (0.5 * max(ld.y, 0.1) * day * (1.0 - 0.7 * cloud_rain()));
  }
  float sky_occ = mix(CLOUD_AMBIENT_FLOOR, 1.0, pow(hf, 0.7));
  vec3 amb = mix(amb_low, amb_top, pow(hf, 0.8)) * mix(CLOUD_SHADE_COOL, vec3(1.0), sky_occ) * (sky_occ * CLOUD_AMBIENT) + ground * ((1.0 - hf) * 0.6);
  if (!is_day) {
    amb += sun_c * (CLOUD_MOON_AMBIENT * sky_occ);
  }
  amb *= mix(0.7, 1.5, thin) * (1.0 - 0.3 * cloud_rain() * (1.0 - hf));
  vec3 l = amb + sun_vis * (sun_c * ls * CLOUD_LIGHT_GAIN + rim + deep + under);
  l = mix(l, vec3(luma(l) * 0.85), CLOUD_THICK_GREY * saturate(tau * 0.25) * saturate(tau_sun * 0.25));
  if (!is_day) {
    l = max(l, CLOUD_HF_NIGHT_FLOOR * luma(sky) * vec3(0.8, 0.92, 1.1));
  }

  vec3 rgb = cloud_finish(l, min(tc, 2500.0), dir, sky, is_day);
  float a = 1.0 - exp(-tau);
  float fade = smoothstep(-0.02, 0.02, dir.y) * (1.0 - smoothstep(3000.0, 4200.0, tc));
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#endif

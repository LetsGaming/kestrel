#ifndef INCLUDE_CLOUDS_MARCH
#define INCLUDE_CLOUDS_MARCH 1

// cloud_main, the main cloud layer along a view ray (one plane at CLOUD_QUALITY 0, the volume above), and cloud_span.

#include "/include/math.glsl"
#include "/include/sky/sky.glsl"
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds/config.glsl"
#include "/include/sky/clouds/weather.glsl"
#include "/include/sky/clouds/density.glsl"
#include "/include/sky/clouds/light.glsl"

#ifdef CLOUD_TRACK_DIST
// Distance sum and weight of the last cloud_main: each sample counts with the share of the pixel it covers.
float cloud_main_dist_sum = 0.0;
float cloud_main_dist_w = 0.0;
#endif

#if CLOUD_QUALITY == 0

// Tier 0: one analytic plane. Thickness drives the opacity (1 - exp), two taps toward the light give the self shadow.
vec4 cloud_main(vec3 dir, vec3 sky) {
  float ay = abs(dir.y);
  vec2 sl = cloud_slab();
  float h = sl.x + 0.35 * sl.y - cameraPosition.y;
  if (ay < 0.01 || h * dir.y <= 0.0) {
    return vec4(0.0, 0.0, 0.0, 1.0);
  }
  float t = abs(h) / ay;
  if (t > 4200.0) {
    return vec4(0.0, 0.0, 0.0, 1.0);
  }
  vec2 hit = cameraPosition.xz + dir.xz * t;
  float time = frameTimeCounter;
  float thick = cloud_plane_thick(hit, time);
  float a = 1.0 - exp(-6.0 * thick);
  float fade = smoothstep(0.01, 0.05, ay) * smoothstep(2.0, 30.0, abs(h));
  if (a * fade < 0.003) {
    return vec4(0.0, 0.0, 0.0, 1.0);
  }

  vec3 ld;
  vec3 sun_c;
  float dw = cloud_light(ld, sun_c);
  vec2 lxz = ld.xz * inversesqrt(max(dot(ld.xz, ld.xz), 0.0001));
  float cosl = dot(dir, ld);
  CloudState cs = cloud_state();
  float sun_vis = smoothstep(-0.05, 0.18, ld.y) * cloud_sun_block(cs);
  float tl = 0.5 * (cloud_plane_thick(hit + lxz * 28.0, time) + cloud_plane_thick(hit + lxz * 70.0, time));
  float ls = exp(-tl * 5.0) * 0.8 + exp(-thick * 2.5) * 0.2;
  float ph = mix(fog_hg(cosl, 0.62), fog_hg(cosl, -0.25), 0.22);
  float lining = fog_hg(max(cosl, 0.0), 0.7) * (1.0 - thick) * (1.0 - cs.rain) * 0.12;
  float powder = mix(1.0, 1.0 - exp(-thick * 7.0), 0.7 * (1.0 - smoothstep(0.6, 0.95, cosl)));

  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  float lu = luma(sky_up);
  vec3 amb_top = (mix(vec3(lu), sky_up, 0.9) * cloud_amb_dim(cs) + 0.004);
  vec3 amb = amb_top * mix(0.3, 1.0, pow(saturate(1.0 - thick), 1.3) * 0.7 + 0.3 * (1.0 - thick));
  vec3 rgb = amb + sun_c * (ls * ph * 0.5 * powder + lining) * sun_vis;
  rgb = cloud_finish(rgb, t, dir, sky, dw, 0.0);
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#else

// Roots of t^2 + 2 b t + c = 0 without cancellation. False when there is no real root.
bool cloud_roots(float b, float c, out float lo, out float hi) {
  float disc = b * b - c;
  lo = 0.0;
  hi = 0.0;
  if (disc < 0.0) {
    return false;
  }
  float q = -(b + (b >= 0.0 ? 1.0 : -1.0) * sqrt(disc));
  float r0 = q;
  float r1 = abs(q) > 0.000001 ? c / q : 0.0;
  lo = min(r0, r1);
  hi = max(r0, r1);
  return true;
}

// Distance range [t0, t1] where the ray crosses the cloud shell: two spheres of radius R + y0 and R + y1 around a point
// CLOUD_EARTH_R under the camera. c is written as (cy - y) (2 R + cy + y), which avoids the cancellation of two huge
// squares in float. False when the ray never crosses it (looking down from below, or only beyond the far limit).
bool cloud_span(vec3 dir, out float t0, out float t1) {
  t0 = 0.0;
  t1 = 0.0;
  // The fade of cloud_main is 0 below -0.16, so no ray under it is marched.
  if (dir.y < -0.16) {
    return false;
  }
  vec2 sl = cloud_slab();
  float y0 = sl.x - CLOUD_BASE_DROP;
  float y1 = sl.x + sl.y;
  float cy = cameraPosition.y;
  float b = (CLOUD_EARTH_R + cy) * dir.y;
  float ci = (cy - y0) * (2.0 * CLOUD_EARTH_R + cy + y0);
  float co = (cy - y1) * (2.0 * CLOUD_EARTH_R + cy + y1);
  float ilo;
  float ihi;
  float olo;
  float ohi;
  bool hit_i = cloud_roots(b, ci, ilo, ihi);
  bool hit_o = cloud_roots(b, co, olo, ohi);
  // The 1500 block window starts where the ray enters the real slab at its base. Counted from the dropped shell, a low ray
  // would lose the part of the window that it spends in the empty drop zone.
  float tw = 0.0;
  if (cy < y0) {
    if (!hit_i || !hit_o) {
      return false;
    }
    t0 = ihi;
    t1 = ohi;
    tw = t0;
    float cb = (cy - sl.x) * (2.0 * CLOUD_EARTH_R + cy + sl.x);
    float blo;
    float bhi;
    if (cloud_roots(b, cb, blo, bhi)) {
      tw = max(t0, bhi);
    }
  } else if (cy <= y1) {
    t0 = 0.0;
    t1 = hit_o ? ohi : 0.0;
    if (hit_i && ilo > 0.0) {
      t1 = min(t1, ilo);
    }
  } else {
    if (!hit_o || olo <= 0.0) {
      return false;
    }
    t0 = olo;
    t1 = ohi;
    tw = t0;
    if (hit_i && ilo > 0.0) {
      t1 = ilo;
    }
  }
  t0 = max(t0, 0.0);
  if (t1 <= t0 || t0 > CLOUD_RANGE_END) {
    return false;
  }
  t1 = min(min(t1, tw + 1500.0), CLOUD_RANGE_END);
  return true;
}

// The part of a view ray where terrain can have clouds in front of it: inside the slab above its real base. The bottoms
// that hang below the base are left out here, or the ground far below the layer would take a share of the cloud.
bool cloud_terrain_span(vec3 dir, out float start, out float stop) {
  start = 0.0;
  stop = 1.0e9;
  vec2 sl = cloud_slab();
  float cy = cameraPosition.y;
  float lo;
  float hi;
  bool hit = cloud_roots((CLOUD_EARTH_R + cy) * dir.y, (cy - sl.x) * (2.0 * CLOUD_EARTH_R + cy + sl.x), lo, hi);
  if (cy < sl.x) {
    if (!hit || hi <= 0.0) {
      return false;
    }
    start = hi;
    return true;
  }
  if (cy > sl.x + sl.y) {
    float t0;
    float t1;
    if (!cloud_span(dir, t0, t1)) {
      return false;
    }
    start = t0;
  }
  if (hit && lo > 0.0) {
    stop = lo;
  }
  return true;
}

// Phase value of one multiple scattering octave, 1 is isotropic. k shrinks the asymmetry per octave. A tight forward
// lobe gives the glow around the sun, a wide one the body, a backward one lifts the side facing away. The cap keeps one
// bright texel from blooming after the upsample.
float cloud_phase(float cs, float k) {
  float fwd = mix(fog_hg(cs, 0.60 * k), fog_hg(cs, 0.90 * k), 0.25);
  return min(mix(fwd, fog_hg(cs, -0.35 * k), 0.20), 24.0);
}

// First octave phase: the larger of a very tight peak (the glow around the sun) and a forward lobe, plus a weak
// back lobe. Capped like cloud_phase.
float cloud_phase_p(float cs) {
  float fwd = max(0.5 * fog_hg(cs, 0.88), fog_hg(cs, 0.62));
  return min(fwd + 0.25 * fog_hg(cs, -0.3), 24.0);
}

// Returns premultiplied cloud color in rgb and the transmittance in a (1 means no cloud). sky is sky_radiance(dir) with
// the horizon haze. A coarse pass (a few big steps, weather map only) finds the first cloud along the ray.
// From there the fine pass steps CLOUD_FINE_MIN to CLOUD_FINE_MAX blocks (longer far away, shorter in dense cloud, longer
// in empty air) with the full density, and ends at the transmittance CLOUD_STOP. The start is jittered
// per pixel and frame (cloud_ign) and the buffer history resolves it. At every CLOUD_LIGHT_EVERY hit sample the sun optical depth
// (CLOUD_LIGHT_TAPS taps with growing spacing), the sky optical depth (CLOUD_UP_TAPS taps) and the short crevice taps are measured and reused
// in between; the light is the octave decay sum of cloud_phase_p and cloud_phase with powder, a warm sun term and a cool
// sky term.
vec4 cloud_main(vec3 dir, vec3 sky) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float t0;
  float t1;
  if (!cloud_span(dir, t0, t1)) {
    return none;
  }
  vec2 sl = cloud_slab();
  float y1 = sl.x + sl.y;
  float cy = cameraPosition.y;
  bool inside = cy > sl.x - CLOUD_BASE_DROP && cy < y1;
  float time = frameTimeCounter;
  vec3 org = vec3(cameraPosition.x, cy, cameraPosition.z);
  float jit = cloud_ign();

  float span = t1 - t0;
  float dc = span / float(CLOUD_COARSE_STEPS);
  float t_start = -1.0;
  for (int i = 0; i < CLOUD_COARSE_STEPS; i++) {
    float tc = t0 + (float(i) + jit) * dc;
    vec3 pc = org + dir * tc;
    if (cloud_weather_lod(pc.xz, time, 2).x > 0.002) {
      t_start = max(t0, tc - dc);
      break;
    }
  }
  if (t_start < 0.0) {
    return none;
  }

  vec3 ld;
  vec3 sun_c;
  float dw = cloud_light(ld, sun_c);
  CloudState cs = cloud_state();
  float day = cs.day;
  float nm = mix(CLOUD_NIGHT_THIN, 1.0, day);
  // Night weight of the contrast changes: 0 from the day/night switch up, so dusk keeps its look.
  float nkn = 1.0 - smoothstep(0.0, 0.45, day);
  float nk_lit = nkn * (1.0 - cs.rain);
  float cosl = dot(dir, ld);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y) * cloud_sun_block(cs);
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb_sky = mix(vec3(luma(sky_up)), sky_up, 0.9);
  vec3 amb_top = amb_sky * cloud_amb_dim(cs) + 0.004;
  vec3 amb_low = amb_top;
  vec3 ground = vec3(0.0);
  float golden = cloud_golden(ld.y, dw, cs.rain);
  vec3 moon_c = cloud_moon_color();
  vec3 n_hue = vec3(1.0);
  float n_tw;
  float n_ref = cloud_night_ref(dir, sky, sky_up, n_hue, n_tw);
#if CLOUD_NIGHT_CORE > 0
  float core_k = nkn * (1.0 - dw) * (1.0 - cs.rain);
#endif
  vec3 glow = vec3(0.0);
  if (dw > 0.0) {
    vec3 side = sky_radiance(normalize(vec3(ld.x, 0.12, ld.z)));
    vec3 amb_low_day = mix(amb_sky, side, (0.3 * (1.0 - smoothstep(0.1, 0.5, ld.y)) + 0.35 * golden) * day) * cloud_amb_dim(cs) + 0.004;
    amb_low = mix(amb_low, amb_low_day, dw);
    glow = sun_c * (0.14 * golden * day * mix(0.6, 1.0, 0.5 + 0.5 * cosl));
    ground = vec3(0.22, 0.24, 0.20) * sun_c * (0.5 * max(ld.y, 0.1) * day * (1.0 - 0.7 * cs.rain)) * dw;
  }
  float powder_k = 1.0 - smoothstep(0.6, 0.95, cosl);
  float lp_len = clamp(sl.y / max(ld.y, 0.15), 100.0, 520.0);
  float phv[CLOUD_MS_OCTAVES];
  phv[0] = cloud_phase_p(cosl);
  for (int o = 1; o < CLOUD_MS_OCTAVES; o++) {
    phv[o] = cloud_phase(cosl, exp2(-float(o)));
  }
  const vec3 EXT = vec3(0.96, 1.0, 1.06);
  vec3 cool = mix(CLOUD_P_COOL, vec3(0.62, 0.80, 1.2), 1.0 - smoothstep(0.1, 0.5, ld.y));
  cool = mix(cool, vec3(0.86, 0.72, 1.12), 0.6 * golden);

  float trans = 1.0;
  float od_light = 0.0;
  float od_up = 0.0;
  float od_short = 0.0;
  float od_ao = 0.0;
  int n_lit = 0;
  vec3 acc = vec3(0.0);
  float hit_t = 0.0;
  float tt = t_start + jit * mix(CLOUD_FINE_MIN, CLOUD_FINE_MAX, smoothstep(600.0, CLOUD_STEP_FAR, t_start));
  float pixel_angle = CLOUD_PIXEL_ANGLE * (CLOUD_REF_HEIGHT / viewHeight) * (CLOUD_REF_PROJ / gbufferProjection[1][1]);
#if CLOUD_DEV_UNDERWATER > 0
  // Under water the clouds are only seen through the surface: longer steps, and the light is measured half as often.
  float uw_step = isEyeInWater == 1 ? 1.5 : 1.0;
  int light_every = isEyeInWater == 1 ? 2 * CLOUD_LIGHT_EVERY : CLOUD_LIGHT_EVERY;
#endif
  for (int i = 0; i < CLOUD_FINE_STEPS; i++) {
    if (tt >= t1) {
      break;
    }
    float ds = mix(CLOUD_FINE_MIN, CLOUD_FINE_MAX, smoothstep(600.0, CLOUD_STEP_FAR, tt));
#if CLOUD_QUALITY < 3
    ds *= 1.0 + CLOUD_STEP_JITTER * (fract(jit + 0.7548776662 * float(i + 1)) - 0.5);
#endif
#if CLOUD_DEV_UNDERWATER > 0
    ds *= uw_step;
#endif
    vec3 p = org + dir * tt;
    float fp = max(tt * pixel_angle, 0.35 * ds);
    float hf;
    float skip;
    float d = cloud_density(p, time, fp, 1, hf, skip);
    float cell_w = cloud_cell_w;
    if (inside) {
      d *= smoothstep(0.0, 24.0, tt);
    }
    if (d <= 0.0003) {
      tt += ds * min(skip, CLOUD_CLEAR_SKIP);
      continue;
    }
    float dtl = ds * mix(1.0, 0.7, saturate(d / (0.6 * CLOUD_SIGMA)));
    float t_here = tt;
    tt += dtl;
#if CLOUD_NIGHT_CORE > 0
    float dn = core_k * smoothstep(0.15, 0.6, d / CLOUD_SIGMA);
    float ext = d * dtl * nm * (1.0 + (CN_CORE_OPAQUE - 1.0) * dn);
#else
    float ext = d * dtl * nm;
#endif
    float tr = exp(-ext);

    if (ext > 0.01) {
#if CLOUD_DEV_UNDERWATER > 0
      if (n_lit % light_every == 0) {
#else
      if (n_lit % CLOUD_LIGHT_EVERY == 0) {
#endif
        if (sun_vis > 0.01) {
          od_light = 0.0;
          float s_prev = 0.0;
          for (int k = 0; k < CLOUD_LIGHT_TAPS; k++) {
            float s_k = CLOUD_P_TAP_MIN * pow(lp_len / CLOUD_P_TAP_MIN, (float(k) + 0.25 + 0.5 * jit) / float(CLOUD_LIGHT_TAPS));
            vec3 lp = p + ld * s_k;
            if (cloud_alt(lp) > y1) {
              break;
            }
            float tap_hf;
            float tap_skip;
            od_light += 1.0 * cloud_density(lp, time, fp, 0, tap_hf, tap_skip) * (s_k - s_prev);
            s_prev = s_k;
          }
        }
        od_up = 0.0;
        float h_prev = 0.0;
        for (int k = 0; k < CLOUD_UP_TAPS; k++) {
          float h_k = 30.0 * pow(8.0, (float(k) + 0.25 + 0.5 * jit) / float(CLOUD_UP_TAPS));
          float up_hf;
          float up_skip;
          od_up += cloud_density(p + vec3(0.0, h_k, 0.0), time, fp, 0, up_hf, up_skip) * (h_k - h_prev);
          h_prev = h_k;
        }
        // Crevices: two short sun taps (6 and 14 blocks) and one short up tap (9 blocks) with the full density, near the
        // camera only, so the gaps between bumps go grey and the bump tops stay bright.
        od_short = 0.0;
        od_ao = 0.0;
#ifdef CLOUD_NO_SHORT_TAPS
        if (false) {
#elif CLOUD_QUALITY >= 3
        if (fp < 10.0) {
#else
        if (CLOUD_SHORT_TAPS > 0 && fp < 10.0) {
#endif
          float sh_hf;
          float sh_skip;
          if (sun_vis > 0.01) {
            od_short = 1.3 * (cloud_density(p + ld * 6.0, time, fp, 1, sh_hf, sh_skip) * 6.0 +
                              cloud_density(p + ld * 14.0, time, fp, 1, sh_hf, sh_skip) * 8.0);
          }
          od_ao = cloud_density(p + vec3(0.0, 9.0, 0.0), time, fp, 1, sh_hf, sh_skip) * 9.0;
        }
      }
      n_lit++;
    }
    float odl = (od_light + od_short) * nm * (1.0 + 0.6 * (1.0 - smoothstep(0.0, 0.5, hf))) * (1.0 + 0.5 * nkn);
    float od = odl + 0.5 * ext;

    vec3 ls = vec3(0.0);
    float a_k = 1.0;
    float b_k = 1.0;
    float pwr = 1.0 - exp(-2.0 * ext - 30.0 * d);
    for (int o = 0; o < CLOUD_MS_OCTAVES; o++) {
      float pwd = o < 2 ? mix(1.0, pwr, (o == 0 ? 0.75 : 0.35) * powder_k) : 1.0;
      ls += a_k * phv[o] * pwd * exp(-b_k * od * EXT);
      a_k *= CLOUD_P_MS_A;
      b_k *= CLOUD_P_MS_B;
    }
    float thin = 1.0 - smoothstep(0.08, 0.6, d / CLOUD_SIGMA);
    float base_k = mix(0.33, 1.0, smoothstep(0.0, 0.5, hf));
    ls *= base_k * (1.0 + 0.3 * smoothstep(0.4, 1.0, hf));
    vec3 rim_c = mix(sun_c, vec3(luma(sun_c)), 0.35 * nk_lit);
    vec3 rim = rim_c * ((1.4 * CLOUD_RIM * min(phv[0], 8.0) + (1.0 - day) * (6.0 - 4.5 * nkn + 3.0 * nk_lit * min(phv[0], 8.0))) * thin * exp(-0.3 * odl));
    rim *= 1.0 + CLOUD_CELL_RIM * cell_w;
#if CLOUD_NIGHT_CORE > 0
    rim *= 1.0 + CN_CORE_RIM * core_k * thin;
#endif
    vec3 deep = sun_c * (0.05 * exp(-0.1 * odl));
    float sky_occ = mix(0.3, 1.0, exp(-0.3 * (od_up + 2.5 * od_ao)));
    vec3 amb = mix(amb_low, amb_top, pow(hf, 0.8)) * mix(cool, vec3(1.0), sky_occ * sky_occ) * (sky_occ * CLOUD_AMBIENT * 1.1 * base_k) +
               ground * ((1.0 - hf) * 0.6 * exp(-0.12 * od_up)) + glow * pow(1.0 - hf, 1.5);
    if (dw < 1.0) {
      float fl_k = mix(0.15, 0.45, hf) * (1.0 - 0.45 * nkn);
      fl_k = mix(fl_k, max(fl_k, CN_FLOOR * mix(0.6, 1.0, hf) / 0.733), nkn * (1.0 - cs.rain));
      vec3 fl_hue = mix(vec3(0.62, 0.74, 1.0), n_hue * 0.733, nkn * CN_TINT * (1.0 - 0.5 * cs.rain));
      vec3 amb_n = max(amb, fl_hue * ((n_ref + 0.004) * fl_k));
      amb_n += moon_c * (1.0 - nkn * mix(CN_CUT, 0.5, cs.rain)) * (CLOUD_MOON_AMBIENT * sky_occ + 0.6 * smoothstep(0.35, 1.0, hf) * sky_occ);
      amb = mix(amb_n, amb, dw);
    }
    amb *= mix(0.7, 1.5, thin) * (1.0 - 0.3 * cs.rain * (1.0 - hf)) * mix(mix(vec3(1.0), vec3(0.86, 0.94, 1.1), thin), vec3(1.0), smoothstep(0.0, 0.4, hf));
    amb *= 1.0 + CLOUD_STORM_COOL * cs.storm;
    float cn_k = nkn * (1.0 - dw) * (1.0 - cs.rain);
    float rim_l = luma(rim);
    rim *= cn_k > 0.0 ? mix(1.0, pow(1.0 + pow(rim_l / ((CN_EDGE - 1.0) * luma(amb) + 0.001), 2.0), -0.5), cn_k) : 1.0;
    vec3 l = amb + sun_vis * (sun_c * ls * (CLOUD_LIGHT_GAIN * (1.0 + 0.8 * nk_lit)) + rim + deep);
#if CLOUD_NIGHT_CORE > 0
    l *= 1.0 - (1.0 - CN_CORE_BODY) * core_k * smoothstep(CN_CORE_BODY_FROM, CN_CORE_BODY_TO, d / CLOUD_SIGMA);
    l *= mix(1.0, pow(1.0 + pow(luma(l) / (CN_CORE_KNEE * (CN_CAP_LIT * n_ref + 0.004)), 3.0), -1.0 / 3.0), core_k);
#endif
    l = mix(l, vec3(luma(l) * 0.85), CLOUD_THICK_GREY * (1.0 - 0.7 * nkn * (1.0 - dw)) * saturate(d / CLOUD_SIGMA) * saturate(odl * 0.25));
    l = mix(l, n_hue * luma(l), nkn * (1.0 - dw) * CN_TINT * (1.0 - cs.rain));
    acc += trans * (1.0 - tr) * l;
#ifdef CLOUD_TRACK_DIST
    cloud_main_dist_sum += trans * (1.0 - tr) * t_here;
    cloud_main_dist_w += trans * (1.0 - tr);
#endif
    if (hit_t == 0.0) {
      hit_t = t_here;
    }
    trans *= tr;
    if (trans < CLOUD_STOP) {
      acc += trans * l;
#ifdef CLOUD_TRACK_DIST
      cloud_main_dist_sum += trans * t_here;
      cloud_main_dist_w += trans;
#endif
      trans = 0.0;
      break;
    }
  }
  float a = 1.0 - trans;
  if (a < 0.003) {
    return none;
  }
  vec3 rgb0 = acc / a;
  // Soft shoulder: above a luma of 1 the cloud colour is compressed, so lit tops keep a gradation instead of clipping to white.
  // The golden weight measures the largest channel instead of the luma, so a warm colour is compressed as a whole and
  // does not clip its red channel to white.
  float lm0 = mix(luma(rgb0), max(rgb0.r, max(rgb0.g, rgb0.b)), golden);
  rgb0 *= lm0 > 1.0 ? (1.0 + 0.9 * (1.0 - exp(-(lm0 - 1.0) / 0.9))) / lm0 : 1.0;
  float core = saturate(luma(rgb0) / (3.0 * luma(sky) + 0.02));
  vec3 rgb = cloud_finish(rgb0, (hit_t > 0.0 ? hit_t : t0) * mix(0.55, 0.3, core), dir, sky, dw, 1.0);
  rgb *= 1.0 + 0.5 * cs.rain_k * (1.0 - smoothstep(0.02, 0.3, dir.y));
  float fade_k = nkn * (1.0 - dw);
  float fade = smoothstep(-0.16, -0.1, dir.y) * (1.0 - smoothstep(mix(CLOUD_FADE_START, 0.55 * CLOUD_RANGE_END, fade_k), CLOUD_RANGE_END, hit_t));
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#endif

#endif

#ifndef INCLUDE_CLOUDS_DENSITY
#define INCLUDE_CLOUDS_DENSITY 1

// Extinction of the cloud volume at a world position, and the 3D noise textures.

#include "/include/math.glsl"
#include "/include/sky/cloud_wind.glsl"
#include "/include/sky/clouds/config.glsl"
#include "/include/sky/clouds/weather.glsl"

// 3D noise (shaders/textures/cloud_shape.bin 64 cubed, cloud_detail.bin 32 cubed; declared in shaders.properties).
uniform sampler3D cloud_shape3d;
uniform sampler3D cloud_detail3d;

float cloud_cell_w = 0.0;

// Altitude of a world position over the curved layer reference: the layer sits on a sphere of radius CLOUD_EARTH_R under
// the camera, so far clouds come down toward the horizon.
float cloud_alt(vec3 p) {
  vec3 r = p - cameraPosition;
  r.y += cameraPosition.y + CLOUD_EARTH_R;
  return length(r) - CLOUD_EARTH_R;
}

// Cloud extinction per block at world position p. hf returns the height inside the cloud, 0 at the base and 1 at its
// top. skip returns how much longer than normal the march may step from here (CLOUD_CLEAR_SKIP in clear sky, 1.4 in air above a dome,
// 1.4 under a cloud bottom, 1 inside or next to cloud). lod 1 is the view march, lod 0 the light taps. The shape is a footprint rule: the core
// measure k of the weather blob minus a ramp that grows with the height fraction u, so the base is wide and
// flat, the top is round and the middle of a big blob is the tallest. Noises on the height vary the tops further. Worley
// erosion and bumps cut lobes into it (after a two scale domain warp) and a ramp ends it: sharp at the sides, soft at the
// top and far away.
float cloud_density_t(vec3 p, float t, float fp, int lod, out float hf, out float skip) {
  hf = 0.0;
  skip = 1.0;
  vec2 sl = cloud_slab();
  float alt = cloud_alt(p);
  float h0 = (alt - sl.x) / sl.y;
  if (h0 < -CLOUD_BASE_DROP / sl.y || h0 > 1.0) {
    return 0.0;
  }
  float hs = max(h0, 0.0) * sl.y;
#if CLOUD_QUALITY >= 3
  vec4 cw = cloud_weather_lod(p.xz + CLOUD_WIND_DIR * (0.04 * hs), t, lod > 0 ? 2 : 0);
#else
  vec4 cw = cloud_weather_lod(p.xz + CLOUD_WIND_DIR * (0.04 * hs), t, lod > 0 ? (fp > CLOUD_COV_LOD_FP ? 1 : 2) : 0);
#endif
  if (cw.x <= 0.002) {
    skip = CLOUD_CLEAR_SKIP;
    return 0.0;
  }
  float rk = cw.z;
  float cellw = (1.0 - smoothstep(0.05, 0.55, cw.w)) * (1.0 - rk);
  cloud_cell_w = cellw;
  float h = h0 - (cw.y - 0.5) * (CLOUD_BASE_SHIFT / sl.y) * (1.0 - rk);
  if (h > 1.0) {
    return 0.0;
  }
  float flat_k = 1.0 - smoothstep(0.15, 0.45, cw.y);
  // The base noise moves the bottom both ways, by the same number of blocks in every weather. Each noise term is at most half its
  // span, so the height is tested with the bounds first, and a sample under the base never computes the noises.
  float noise_span = CLOUD_BASE_NOISE * (1.0 - 0.5 * flat_k);
  float hb_max = h + 0.5 * (noise_span + CLOUD_BASE_FINE + CLOUD_BASE_ROLL) / sl.y;
  if (hb_max <= 0.0) {
    skip = 1.4;
    return 0.0;
  }
  float bn = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 230.0) + vec2(3.3, 8.8));
  float b2 = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 85.0) + vec2(8.1, 2.4));
  float hb_part = h + ((bn - 0.5) * noise_span + (b2 - 0.5) * CLOUD_BASE_FINE + 0.5 * CLOUD_BASE_ROLL) / sl.y;
  if (hb_part <= 0.0) {
    skip = 1.4;
    return 0.0;
  }
  float roll = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 550.0) + vec2(1.4, 6.9));
  float hb = h + ((bn - 0.5) * noise_span + (b2 - 0.5) * CLOUD_BASE_FINE + (roll - 0.5) * CLOUD_BASE_ROLL) / sl.y;
  if (hb <= 0.0) {
    skip = 1.4;
    return 0.0;
  }
  float tall = smoothstep(0.65, 0.95, cw.y);
  float thin = 1.0 - smoothstep(0.04, 0.16, cw.y);
  float ht = mix(mix(0.28, 0.46, tall), 0.15, flat_k);
  ht = mix(ht, 0.1, thin);
  ht = mix(ht, 0.5, rk);
  ht *= mix(0.78, 1.22, bn);
  ht *= mix(0.65, 1.45, cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 1500.0) + vec2(9.7, 4.1)));
  ht *= 1.0 + CLOUD_CELL_TOP * cellw * (b2 - 0.5) * 1.6;
  float bot = smoothstep(0.0, mix(0.05, 0.11, flat_k) * (1.0 - CLOUD_CELL_BASE * cellw), hb);
  float u = max(h, 0.0) / ht;
  float kk = saturate(cw.w * 1.15 + 0.05);
  vec2 wnd = cloud_wind(t);
  vec3 pw = vec3(p.x + wnd.x, alt + t * 0.4, p.z + wnd.y);
  pw.xz += CLOUD_WARP_K * CLOUD_WARP * vec2(sin(pw.y * 0.05 + pw.z * 0.021), cos(pw.y * 0.043 + pw.x * 0.019));
  pw.xz += CLOUD_WARP_K * 0.3 * CLOUD_WARP * vec2(sin(pw.z * 0.071 + pw.y * 0.11), cos(pw.x * 0.083 - pw.y * 0.09));
  // Egg: the core measure minus a height ramp, so the base is wide and the top thin. Two Worley erosion terms, squared and
  // weighted by how far the egg is from solid, cut lobes into it (thick cores resist). A contrast ramp that is wide at the
  // base and narrow at the top ends it: soft bases, crisp tops. The lobe term is mixed between 600 and 300 blocks by a
  // 1100 block noise, so lobes have mixed sizes. Light taps (lod 0) skip the detail tap.
  float egg = saturate(kk * 1.4 + 0.1 - CLOUD_P_EGG * pow(0.75 * u, 2.2)) * bot;
  float d0 = egg * mix(CLOUD_BASE_THIN, 1.0, smoothstep(0.0, 0.3, u + (b2 - 0.5) * 0.5));
  float zen = 1.0 - smoothstep(120.0, 800.0, length(p.xz - cameraPosition.xz));
  d0 *= mix(1.0, smoothstep(0.25, 0.55, bn), CLOUD_ZENITH_GAP * zen * (1.0 - rk));
  if (rk > 0.02) {
    vec2 dq = CLOUD_R15 * (p.xz + cloud_wind(t));
    float st = cloud_vnoise2(vec2(dq.x * (1.0 / 180.0), dq.y * (1.0 / 620.0)) + vec2(2.6, 9.4));
    d0 *= mix(1.0, 0.4 + 1.1 * st, rk * CLOUD_DECK_STREAK);
  }
  d0 *= smoothstep(0.02, 0.5, cw.x) * (1.0 - 0.6 * thin * (1.0 - rk));
  d0 *= mix(1.0, CLOUD_HANG_THIN, saturate(-h * sl.y / CLOUD_HANG_BLOCKS));
  if (rk > 0.02) {
    float rp = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 260.0) + vec2(5.2, 1.9));
    d0 *= mix(1.0, 0.45 + 1.2 * rp, rk * 0.9);
  }
  hf = saturate(h / max(ht, 0.06));
  if (d0 <= 0.0) {
    skip = 1.4;
    return 0.0;
  }
  if (lod == 0) {
    // A light tap has the fixed fine term, so its erosion is at least this. A sample that cannot pass the ramp even then
    // skips the shape fetch.
    float we0 = 0.6 * (1.0 - 0.3 * hf);
    float d1_max = d0 - CLOUD_P_ERODE * (we0 * 0.25) * (1.0 + 0.5 * (1.0 - d0)) * (1.0 + 0.6 * rk) + 0.03 + 0.2 * rk;
    if (d1_max <= 0.08) {
      return 0.0;
    }
  }
  // The shape texture is read at 3.5 times its scale (its y period is half the xz period, so the height factor is 1.75):
  // round cells of about 170 and 85 blocks, mixed by a 700 block noise. The detail term is two billow octaves (80 and 40
  // blocks) that fade by footprint. At CLOUD_QUALITY 1 the march steps are 24 to 48 blocks, about one sample per
  // feature, so the 40 block octave can still alias there.
  vec4 sh = textureLod(cloud_shape3d, vec3(pw.x, 0.42 * pw.y, pw.z) * (6.0 / CLOUD_SHAPE_PERIOD), 0.0);
  float lw = smoothstep(0.35, 0.65, cloud_vnoise2(CLOUD_ROT * (p.xz + wnd) * (1.0 / 700.0) + vec2(6.1, 1.7)));
  float e1 = mix(0.45, smoothstep(0.25, 0.72, 1.0 - mix(sh.g, sh.b, lw)), 1.0 - smoothstep(40.0, 110.0, fp));
  float e2 = 0.5;
  float bump = 0.0;
#ifdef CLOUD_NO_DETAIL
  if (false) {
#else
  if (lod > 0) {
#endif
    vec2 rr = CLOUD_ROT * pw.xz;
    // Cauliflower: three finer billow octaves (27, 13 and 7 blocks) are added as bumps, strongest where the density is low
    // (edges and tops). Each fades to its mean with the pixel footprint, so it never aliases.
    vec3 q3 = vec3(rr.x, 0.5 * pw.y, rr.y) * (3.1 / CLOUD_DETAIL_PERIOD);
    vec4 db = textureLod(cloud_detail3d, q3, 0.0);
    float g1 = 1.0 - smoothstep(12.0, 40.0, fp);
#if CLOUD_QUALITY >= 3
    float g2 = 1.0 - smoothstep(6.0, 20.0, fp);
    float g3 = 1.0 - smoothstep(3.0, 10.0, fp);
    float bub = 0.5 * mix(0.5, db.r, g1) + 0.3 * mix(0.5, db.g, g2) + 0.2 * mix(0.5, db.b, g3);
#else
    float bub = 0.7 * mix(0.5, db.r, g1) + 0.15;
#endif
    bump = smoothstep(0.3, 0.75, bub) - 0.5;
    vec4 dt = textureLod(cloud_detail3d, vec3(rr.x, 0.5 * pw.y, rr.y) / CLOUD_DETAIL_PERIOD, 0.0);
    float f1 = 1.0 - smoothstep(16.0, 48.0, fp);
    float f2 = 1.0 - smoothstep(8.0, 24.0, fp);
#if CLOUD_QUALITY >= 3
    float f3 = 1.0 - smoothstep(4.0, 12.0, fp);
    e2 = 0.4 * mix(0.5, 1.0 - dt.r, f1) + 0.33 * mix(0.5, 1.0 - dt.g, f2) + 0.27 * mix(0.5, 1.0 - dt.b, f3);
#else
    e2 = 0.55 * mix(0.5, 1.0 - dt.r, f1) + 0.45 * mix(0.5, 1.0 - dt.g, f2);
#endif
    e2 = smoothstep(0.3, 0.7, e2);
  }
  float we = 0.6 * (1.0 - 0.3 * hf);
  float eterm = (1.0 - we) * e1 * e1 + we * e2 * e2;
  if (lod > 0) {
    eterm = max(0.23 + (eterm - 0.23) * (1.0 + CLOUD_CELL_CONTRAST * cellw), 0.0);
  }
  float eros = CLOUD_P_ERODE * eterm * (1.0 + 0.5 * (1.0 - d0));
  float d1 = d0 - eros * (1.0 + 0.6 * rk) + 0.03 + 0.2 * rk + CLOUD_P_BUMP * bump * smoothstep(0.02, 0.25, d0) * (1.0 - 0.8 * smoothstep(0.3, 0.95, d0));
  float sw = mix(CLOUD_P_SOFT, CLOUD_P_CRISP, smoothstep(0.1, 0.7, hf)) + 0.25 * saturate((fp - 2.0) * (1.0 / 11.0));
  sw *= 1.0 - CLOUD_CELL_EDGE * cellw;
  return smoothstep(0.08, 0.08 + min(sw, 0.9), d1) * (1.0 + (1.0 - 0.6 * rk) * (1.0 - smoothstep(0.0, 0.3, hf))) * (1.0 - 0.4 * e2) * (1.0 - 0.3 * e1) * CLOUD_SIGMA * (1.0 + (0.6 + CLOUD_STORM_DENSITY * cloud_storm()) * rk);
}

float cloud_density(vec3 p, float t, float fp, int lod, out float hf, out float skip) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, t);
  if (k >= 1.0) {
    return cloud_density_t(p, t, fp, lod, hf, skip);
  }
  float d = 0.0;
  hf = 0.0;
  skip = 1.0;
  for (int i = 0; i < 2; i++) {
    float wi = wrap_weight(k, i);
    float h2;
    float s2;
    d += wi * cloud_density_t(p, wrap_time(t, i), fp, lod, h2, s2);
    hf += wi * h2;
    skip = min(skip, s2);
  }
  return d;
}

#endif

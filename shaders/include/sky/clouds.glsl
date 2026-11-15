#ifndef INCLUDE_CLOUDS
#include "/include/sky/cloud_mode.glsl"
#define INCLUDE_CLOUDS 1

#include "/include/sky/fog.glsl"

// Internal diagnosis switch, not a menu option. 0 off. 1 density only (grey). 2 view optical depth (grey, 1 at depth 10).
// 3 history weight of the accumulation (set in deferred_clouds). 4 no detail erosion (mean erosion everywhere).
// 5 the march jitter value (grey; with accumulation on it must average to flat grey, a visible static pattern means the
// jitter does not change per frame). 6 weather core measure at the middle of the span. 7 sun transmittance of the light
// march at the first lit sample. 8 sky occlusion tap at the first lit sample. Debug greys replace the sky behind them
// (transmittance 0).
#ifndef CLOUD_DEBUG
#define CLOUD_DEBUG 0
#endif

#if DIMENSION == 0 && CLOUDS_AMOUNT > 0 && !defined(LOD_PATH)
#define CLOUDS_ACTIVE 1
uniform float cloudHeight;
// Height-field cloud textures (shaders/textures/cloud_hf_shape.png 256 squared, cloud_hf_detail.png 128 squared; declared in shaders.properties).
uniform sampler2D cloud_hf_shape;
uniform sampler2D cloud_hf_detail;
#if CLOUD_QUALITY > 0
#define CLOUD_BUFFERED 1
#define CLOUD_BUF_DIV 2.0
#endif
#endif

#ifdef CLOUDS_ACTIVE

// ---------------------------------------------------------------------------------------------------------------------
// Tuning constants. Every look value of the cloud volume lives here, so one edit changes it. Lengths are in blocks.
// ---------------------------------------------------------------------------------------------------------------------

// Optics. Sigma is the extinction per block at full density. The pixel angle is the width of one half resolution pixel
// (the detail octaves fade out by it).
const float CLOUD_SIGMA = 0.07;
const float CLOUD_PIXEL_ANGLE = 0.0045;

// Weather layout. The big grid holds the main clouds (cell is the grid size, the blob radius is 0.28 to 0.5 of a cell, so
// 130 to 300 blocks wide). The small grid holds puffs (about 60 to 120 blocks wide). Two slow noises decide where blobs
// exist: the clump noise gives groups with clear lanes between them (it spans a few thousand blocks), the sheet term
// lifts the sum in the densest groups so neighbouring blobs merge into one big mass (up to 2000 blocks).
const float CLOUD_CELL = 600.0;
const float CLOUD_CELL_SMALL = 210.0;
const float CLOUD_CLUMP_SCALE = 2400.0;
const float CLOUD_CLUMP2_SCALE = 1300.0;
// Share of grid cells that hold a cloud for CLOUDS_AMOUNT 1, 2 and 3 (Few, Normal, Many).
const vec3 CLOUD_PRES_AMOUNT = vec3(0.45, 0.62, 0.80);
// Big grid presence: region noise (6000 blocks) and clump noise strength, and a fixed offset. Small grid presence: share of the
// amount, clump strength and offset.
const float CLOUD_PRES_REGION = 0.5;
const float CLOUD_PRES_CLUMP = 0.9;
const float CLOUD_PRES_BIG_OFFSET = 0.05;
const float CLOUD_SMALL_SHARE = 0.9;
const float CLOUD_SMALL_CLUMP = 1.4;
const float CLOUD_SMALL_OFFSET = 0.0;
// Weight of the small puffs in the sum, strength of the lobes on the blob outline (0 is a plain ellipse), the sheet start
// (clump noise level), sheet height and how much the amount shifts it.
const float CLOUD_SMALL_WEIGHT = 0.9;
const float CLOUD_LOBE = 0.25;
const float CLOUD_SHEET_START = 0.64;
const float CLOUD_SHEET_AMOUNT = 0.3;
const float CLOUD_SHEET_BIAS = 0.8;
// Ragged edge noise on the weather sum (amplitude) and the domain warp of the weather map (blocks).
const float CLOUD_RAGGED = 0.3;
const float CLOUD_WEATHER_WARP = 150.0;

// Shape. Warp bends the detail noise (blocks). Erode is the erosion strength at mid height, and the top factor how much
// stronger it gets toward the top (wispy tops). Wisp is the share of ridged (sharp peaks) instead of billow (round lobes)
// in the first octave at the top. Edge near is the width of the final density ramp close to the camera and top soft the extra
// width at the top of a cloud (sharp sunlit edges, soft wispy tops).
const float CLOUD_WARP = 42.0;
// Blob outline warp (blocks, applied to the weather position before the blob distance, so outlines are not ellipses),
// and top shear (how far the top of a cloud leans along the wind, in blocks per block of height).
const float CLOUD_BLOB_WARP = 70.0;
const float CLOUD_SHEAR = 0.35;
// Share of the type noise (3000 blocks) in the cloud type. More gives whole regions of flat broken cloud or of piled cumulus.
const float CLOUD_TYPE_REGION = 0.55;
// Strength of the thick and thin patches in rain and overcast (0 is a uniform deck).
const float CLOUD_DECK_PATCH = 1.2;
// Underside. Base shift moves the base of a cloud up or down by its type (blocks), base thin is the density share at the very
// bottom (the base fades in instead of ending in a hard surface), base erode adds erosion near the base, zenith erode and
// zenith gap break the layer straight overhead (the layer is only 120 to 480 blocks above the eye, so the base is seen close
// up there). Deck streak is the strength of wind-stretched streaks in rain and overcast.
const float CLOUD_BASE_SHIFT = 70.0;
const float CLOUD_BASE_THIN = 0.3;
const float CLOUD_BASE_ERODE = 1.6;
const float CLOUD_ZENITH_ERODE = 0.5;
const float CLOUD_ZENITH_GAP = 0.7;
const float CLOUD_DECK_STREAK = 0.8;
const float CLOUD_ERODE = 0.95;
const float CLOUD_ERODE_TOP = 1.0;
const float CLOUD_WISP = 0.7;
const float CLOUD_EDGE_NEAR = 0.12;
const float CLOUD_TOP_SOFT = 0.3;

// Light. Gain scales the direct sun term. Ambient is the sky light inside the cloud, ambient floor the share that an
// underside keeps when a thick cloud sits above it. Ms atten is how fast the extinction grows per scattering octave (0.5
// is the physical halving, larger gives darker shade). Rim is the silver lining strength. Shade cool tints the ambient of
// shaded parts. Thick grey darkens and greys dense cores, so thin parts stay white.
const float CLOUD_LIGHT_GAIN = 1.0;
const float CLOUD_AMBIENT = 0.6;
const float CLOUD_AMBIENT_FLOOR = 0.15;
const float CLOUD_MS_ATTEN = 0.65;
const float CLOUD_RIM = 0.7;
const vec3 CLOUD_SHADE_COOL = vec3(0.86, 0.93, 1.06);
const float CLOUD_THICK_GREY = 0.3;
// Night. Thin scales the extinction at night (1 is the day value), so thin cloud lets the moon, its halo and the stars through.
// Moon gain scales the moonlight on clouds, moon ambient adds a share of it as fill (so night clouds are not one dark grey),
// cap is the night luma limit as a multiple of the sky luma.
const float CLOUD_NIGHT_THIN = 0.5;
const float CLOUD_MOON_GAIN = 2.5;
const float CLOUD_MOON_AMBIENT = 0.25;
const float CLOUD_NIGHT_CAP = 2.4;
// Side sky light mixed into the underside at a low sun (sunset glow on the base).
const float CLOUD_SUNSET_BASE = 0.7;

// Radius of the sphere that bends the layer down toward the horizon.
const float CLOUD_EARTH_R = 24000.0;

// Shared cloud base height in world Y, used by the sky march, the water reflection, the light shafts and the ground
// shadows. CLOUDS_HEIGHT 0 follows the game value (192.33 if the uniform is unusable). CLOUDS_LIFT_TALL 1 adds up to
// 64 blocks while the camera is above y 200, blended over 96 blocks so the layer never pops (rises no faster than the camera).
float cloud_base_y() {
#if CLOUDS_HEIGHT > 0
  float base = float(CLOUDS_HEIGHT);
#else
  float base = cloudHeight > 1.0 ? cloudHeight : 192.33;
#endif
#if CLOUDS_LIFT_TALL == 1
  base += 64.0 * smoothstep(200.0, 296.0, cameraPosition.y);
#endif
  return base;
}

float cloud_hash2(vec2 p) {
  p = fract(p * vec2(0.1031, 0.1030));
  p += dot(p, p.yx + 33.33);
  return fract((p.x + p.y) * p.x);
}

float cloud_hash3(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.zyx + 31.32);
  return fract((p.x + p.y) * p.z);
}

float cloud_vnoise2(vec2 p) {
  vec2 i = floor(p);
  vec2 f = p - i;
  vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  float a = cloud_hash2(i);
  float b = cloud_hash2(i + vec2(1.0, 0.0));
  float c = cloud_hash2(i + vec2(0.0, 1.0));
  float d = cloud_hash2(i + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float cloud_vnoise3(vec3 p) {
  vec3 i = floor(p);
  vec3 f = p - i;
  vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  float a = mix(mix(cloud_hash3(i), cloud_hash3(i + vec3(1.0, 0.0, 0.0)), u.x),
                mix(cloud_hash3(i + vec3(0.0, 1.0, 0.0)), cloud_hash3(i + vec3(1.0, 1.0, 0.0)), u.x), u.y);
  float b = mix(mix(cloud_hash3(i + vec3(0.0, 0.0, 1.0)), cloud_hash3(i + vec3(1.0, 0.0, 1.0)), u.x),
                mix(cloud_hash3(i + vec3(0.0, 1.0, 1.0)), cloud_hash3(i + vec3(1.0, 1.0, 1.0)), u.x), u.y);
  return mix(a, b, u.z);
}

// Wind frame turned 15 degrees, and a 37 degree turn for the detail octaves, so nothing lines up with the world axes.
const mat2 CLOUD_R15 = mat2(0.96593, -0.25882, 0.25882, 0.96593);
const mat2 CLOUD_ROT = mat2(0.8, -0.6, 0.6, 0.8);

// Weather state for the clouds. wetness is rainStrength smoothed by Iris (half lives in shaders.properties), so coverage
// builds and clears over tens of seconds. rainStrength only leads slightly at the start of rain.
float cloud_rain() {
  return saturate(max(wetness * 1.25, rainStrength * 0.3));
}

vec2 cloud_wind(float t) {
  return vec2(3.0, 1.1) * t;
}

float cloud_rain_k() {
  return saturate(cloud_rain() * 1.7);
}

const vec2 CLOUD_WIND_DIR = vec2(0.939, 0.344);

// Smooth absolute value: round lobes with a soft crease instead of a sharp one.
float cloud_sabs(float x) {
  return sqrt(x * x + 0.012);
}

// Slab of the cloud layer: x is the base height, y the full thickness.
vec2 cloud_slab() {
  return vec2(cloud_base_y() - 22.0 * cloud_rain(), mix(360.0, 200.0, cloud_rain()));
}

// Coverage map (v11), the single source of the cloud layout for the height-field march, the ground shadow, the water plane and
// the light shafts. x is the cloud mask 0 to 1 (0 is clear sky), y is the cloud type (low flat, mid cumulus, high towering), z
// is the local rain amount, w is the core measure (0 at the rim of a cloud, 1 well inside). Three octaves of the alpha channel
// of the shape texture (tiles of 1600, 650 and 280 blocks) after a domain warp, compared with a threshold per CLOUDS_AMOUNT
// (the texture alpha has a flat histogram, so the sum has a mean of 0.5 and a spread of about 0.175: the thresholds give about 20,
// 38 and 58 percent cover). Rain moves in as a front: the local amount leads in places that sit early along a ragged line across
// the wind and lags elsewhere. lod 0 skips the third octave and the type noise (shadow taps).
const vec3 CLOUD_HF_COV_TILE = vec3(1600.0, 650.0, 280.0);
const float CLOUD_HF_WARP = 60.0;
const float CLOUD_HF_TYPE_TILE = 900.0;
const vec3 CLOUD_HF_COV_W = vec3(0.46, 0.34, 0.20);
const vec3 CLOUD_HF_COV_THR = vec3(0.647, 0.553, 0.465);
const float CLOUD_HF_COV_SOFT = 0.06;
const float CLOUD_HF_COV_CORE = 0.22;

// Bilinear read of a tileable power of two texture with wrap, by hand, so the sampler settings of Iris do not matter. uv is in tiles.
vec4 cloud_hf_fetch(sampler2D tex, vec2 uv) {
  ivec2 sz = textureSize(tex, 0);
  vec2 p = uv * vec2(sz) - 0.5;
  ivec2 i = ivec2(floor(p));
  vec2 fr = p - vec2(i);
  ivec2 m = sz - 1;
  vec4 a = texelFetch(tex, i & m, 0);
  vec4 b = texelFetch(tex, (i + ivec2(1, 0)) & m, 0);
  vec4 c = texelFetch(tex, (i + ivec2(0, 1)) & m, 0);
  vec4 d = texelFetch(tex, (i + ivec2(1, 1)) & m, 0);
  return mix(mix(a, b, fr.x), mix(c, d, fr.x), fr.y);
}

vec4 cloud_hf_cov(vec2 xz, float t, int lod) {
  vec2 q = CLOUD_R15 * (xz + cloud_wind(t));
  vec2 a = q + CLOUD_HF_WARP * vec2(sin(q.y * (1.0 / 410.0) + 1.3), sin(q.x * (1.0 / 530.0) + 4.1));
  float n1 = cloud_hf_fetch(cloud_hf_shape, a / CLOUD_HF_COV_TILE.x + vec2(0.17, 0.61)).a;
  float n2 = cloud_hf_fetch(cloud_hf_shape, a / CLOUD_HF_COV_TILE.y + vec2(0.71, 0.29)).a;
  float n3 = 0.5;
  float tyr = 0.5;
  if (lod > 0) {
    n3 = cloud_hf_fetch(cloud_hf_shape, CLOUD_ROT * a / CLOUD_HF_COV_TILE.z + vec2(0.43, 0.83)).a;
    tyr = cloud_hf_fetch(cloud_hf_shape, a / CLOUD_HF_TYPE_TILE + vec2(0.37, 0.11)).a;
  }
  float s = dot(vec3(n1, n2, n3), CLOUD_HF_COV_W);
  float rk = 0.0;
  if (cloud_rain() > 0.0) {
    vec2 wp = vec2(-CLOUD_WIND_DIR.y, CLOUD_WIND_DIR.x);
    float fr = cloud_vnoise2(vec2(dot(xz, CLOUD_WIND_DIR) * (1.0 / 3200.0), dot(xz, wp) * (1.0 / 7000.0)) + vec2(4.2, 1.7));
    float g = smoothstep(0.15, 0.85, fr);
    rk = saturate(cloud_rain_k() * 2.2 - 1.2 * g);
  }
  float thr0 = CLOUDS_AMOUNT == 1 ? CLOUD_HF_COV_THR.x : (CLOUDS_AMOUNT == 2 ? CLOUD_HF_COV_THR.y : CLOUD_HF_COV_THR.z);
  float deck = 0.3 * rk * mix(0.4, 1.2, saturate(n2 * 0.7 + n1 * 0.5 + 0.1));
  float thr = thr0 - 0.2 * rk;
  float c = smoothstep(thr, thr + CLOUD_HF_COV_SOFT, s + deck);
  c = saturate(c + rk * 0.6);
  float k = saturate((s + deck - thr) * (1.0 / CLOUD_HF_COV_CORE));
  float ty = saturate(0.5 + (tyr - 0.5) * 1.4 + 0.3 * (k - 0.5));
  return vec4(c, ty, rk, k);
}

vec4 cloud_weather_lod(vec2 xz, float t, int lod) {
  return cloud_hf_cov(xz, t, lod);
}

vec4 cloud_weather4(vec2 xz, float t, bool fine) {
  return cloud_weather_lod(xz, t, fine ? 2 : 1);
}

vec3 cloud_weather(vec2 xz, float t, bool fine) {
  return cloud_weather4(xz, t, fine).xyz;
}

// Altitude of a world position over the curved layer reference: the layer sits on a sphere of radius CLOUD_EARTH_R under
// the camera, so far clouds come down toward the horizon.
float cloud_alt(vec3 p) {
  vec3 r = p - cameraPosition;
  r.y += cameraPosition.y + CLOUD_EARTH_R;
  return length(r) - CLOUD_EARTH_R;
}

// Detail erosion value, about 0.4 on average (high means more solid). The first octave mixes a billow (round lobes of about 130
// blocks, the cauliflower, low in the cloud) with a ridged form (sharp peaks and creases, toward the top, so tops break up
// into wisps). hf is the height fraction inside the cloud. The finer octaves are smooth noise. fp is the world size of one
// pixel at the sample. An octave fades to its mean once the pixel is larger than a fraction of its wavelength, so the
// detail never aliases into holes at a distance. lod 0 (light taps) keeps only the first octave. CLOUD_OCTAVES sets how many
// octaves the view march uses (2 to 4).
float cloud_detail(vec3 pw, float fp, int lod, float hf) {
  vec2 r = CLOUD_ROT * pw.xz;
  float f1 = 1.0 - smoothstep(8.0, 40.0, fp);
  float bil = cloud_sabs(2.0 * cloud_vnoise3(vec3(r.x / 130.0 + 6.6, pw.y / 100.0, r.y / 130.0 + 1.1)) - 1.0);
  float rid = 1.0 - bil;
  float n = 0.44 * mix(0.3, mix(bil, rid, CLOUD_WISP * smoothstep(0.45, 1.0, hf)), f1);
  if (lod > 0) {
    float f2 = 1.0 - smoothstep(4.0, 18.0, fp);
    float v2 = cloud_vnoise3(vec3(r.y / 60.0 + 1.7, pw.y / 45.0, -r.x / 60.0 + 0.3));
    n += 0.36 * mix(0.5, mix(v2, cloud_sabs(2.0 * v2 - 1.0), 0.3 + 0.5 * smoothstep(0.3, 0.9, hf)), f2);
#if CLOUD_OCTAVES >= 3
    float f3 = 1.0 - smoothstep(2.0, 8.0, fp);
    n += 0.1;
    if (f3 > 0.0) {
      n += 0.2 * f3 * (cloud_vnoise3(vec3(r.x / 26.0 + 4.1, pw.y / 20.0, r.y / 26.0 + 2.3)) - 0.5);
    }
#else
    n += 0.1;
#endif
#if CLOUD_OCTAVES >= 4
    float f4 = 1.0 - smoothstep(1.0, 4.0, fp);
    if (f4 > 0.0) {
      n += 0.1 * f4 * (cloud_vnoise3(vec3(r.y / 11.0 + 2.9, pw.y / 8.0, -r.x / 11.0 + 5.5)) - 0.5);
    }
#endif
  } else {
    n += 0.25;
  }
  return n;
}

// Cloud extinction per block at world position p. hf returns the height inside the cloud, 0 at the base and 1 at its
// top. skip returns how much longer than normal the march may step from here (2 in clear sky, 1.4 in air above a dome,
// 1 inside or next to cloud). lod 1 is the view march, lod 0 the light taps. The shape is a footprint rule: the core
// measure k of the weather blob must exceed a threshold that grows with the height fraction u, so the base is wide and
// flat, the top is round and the middle of a big blob is the tallest. A 230 block noise on the height varies
// the tops further. The detail term erodes it (billow lobes below, ridged wisps above, after a two scale domain warp) and
// a ramp ends it: sharp at the sides, soft at the top and far away.
float cloud_density(vec3 p, float t, float fp, int lod, out float hf, out float skip) {
  hf = 0.0;
  skip = 1.0;
  vec2 sl = cloud_slab();
  float alt = cloud_alt(p);
  float h0 = (alt - sl.x) / sl.y;
  if (h0 < -0.25 || h0 > 1.0) {
    return 0.0;
  }
  float hs = max(h0, 0.0) * sl.y;
  vec4 cw = cloud_weather_lod(p.xz + CLOUD_WIND_DIR * (CLOUD_SHEAR * hs), t, lod > 0 ? 2 : 0);
  if (cw.x <= 0.002) {
    skip = 2.0;
    return 0.0;
  }
  float rk = cw.z;
  float h = h0 - (cw.y - 0.5) * (CLOUD_BASE_SHIFT / sl.y) * (1.0 - rk);
  if (h < 0.0 || h > 1.0) {
    return 0.0;
  }
  float tall = smoothstep(0.55, 0.9, cw.y);
  float flat_k = 1.0 - smoothstep(0.15, 0.45, cw.y);
  float thin = 1.0 - smoothstep(0.04, 0.16, cw.y);
  float ht = mix(mix(0.5, 0.95, tall), 0.26, flat_k);
  ht = mix(ht, 0.14, thin);
  ht = mix(ht, 0.5, rk);
  float bn = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 230.0) + vec2(3.3, 8.8));
  ht *= mix(0.78, 1.22, bn);
  float b2 = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 85.0) + vec2(8.1, 2.4));
  float hb = h + (bn - 0.5) * 0.16 * (1.0 - 0.5 * flat_k) + (b2 - 0.5) * 0.08;
  float bot = smoothstep(0.0, mix(0.05, 0.11, flat_k), hb);
  float u = h / ht;
  float kk = saturate(cw.w * 1.15 + 0.05);
  float d0 = saturate(2.2 * (kk - 0.9 * pow(u, 1.7))) * bot;
  d0 *= mix(CLOUD_BASE_THIN, 1.0, smoothstep(0.0, 0.3, u + (b2 - 0.5) * 0.5));
  float zen = 1.0 - smoothstep(120.0, 800.0, length(p.xz - cameraPosition.xz));
  d0 *= mix(1.0, smoothstep(0.25, 0.55, bn), CLOUD_ZENITH_GAP * zen * (1.0 - rk));
  if (rk > 0.02) {
    vec2 dq = CLOUD_R15 * (p.xz + cloud_wind(t));
    float st = cloud_vnoise2(vec2(dq.x * (1.0 / 180.0), dq.y * (1.0 / 620.0)) + vec2(2.6, 9.4));
    d0 *= mix(1.0, 0.4 + 1.1 * st, rk * CLOUD_DECK_STREAK);
  }
  d0 *= saturate(cw.x * 1.6) * (1.0 - 0.6 * thin * (1.0 - rk));
  hf = saturate(h / max(ht, 0.2));
  if (d0 <= 0.0) {
    skip = 1.4;
    return 0.0;
  }
  vec2 wnd = cloud_wind(t);
  vec3 pw = vec3(p.x + wnd.x, alt + t * 0.4, p.z + wnd.y);
  pw.xz += CLOUD_WARP * vec2(sin(pw.y * 0.05 + pw.z * 0.021), cos(pw.y * 0.043 + pw.x * 0.019));
  pw.xz += 0.3 * CLOUD_WARP * vec2(sin(pw.z * 0.071 + pw.y * 0.11), cos(pw.x * 0.083 - pw.y * 0.09));
#if CLOUD_DEBUG == 4
  float n = 0.4;
#else
  float n = cloud_detail(pw, fp, lod, hf);
#endif
  float e_amp = CLOUD_ERODE * (0.35 + CLOUD_ERODE_TOP * pow(hf, 1.2)) * (1.0 - 0.3 * rk);
  e_amp *= (1.0 + CLOUD_BASE_ERODE * (1.0 - smoothstep(0.0, 0.35, hf))) * (1.0 + CLOUD_ZENITH_ERODE * zen);
  float eros = e_amp * (1.0 - saturate((n - 0.15) * 1.8));
  float d1 = saturate((d0 - eros) / max(1.0 - eros, 0.2));
  float sw = CLOUD_EDGE_NEAR + CLOUD_TOP_SOFT * hf * hf + 0.65 * saturate((fp - 2.0) * (1.0 / 11.0));
  return smoothstep(0.0, min(sw, 0.9), d1) * CLOUD_SIGMA * (1.0 + 1.2 * rk);
}

// Thickness 0 to 1 of the flat cloud plane at world xz: the weather map with a 2D billow erosion. Used by tier 0 and by
// the water reflection.
float cloud_plane_thick(vec2 xz, float t) {
  vec3 cw = cloud_weather(xz, t, true);
  if (cw.x <= 0.002) {
    return 0.0;
  }
  vec2 q = CLOUD_ROT * (CLOUD_R15 * (xz + cloud_wind(t)));
  float n = 0.5 * cloud_sabs(2.0 * cloud_vnoise2(q * (1.0 / 90.0) + vec2(6.6, 1.1)) - 1.0) +
            0.3 * cloud_vnoise2(vec2(q.y, -q.x) * (1.0 / 40.0) + vec2(1.7, 0.3)) +
            0.2 * cloud_vnoise2(q * (1.0 / 18.0) + vec2(4.1, 2.3));
  float d = saturate(cw.x * 1.5 - 0.1 + (n - 0.4) * 0.9 * (1.0 - cloud_rain() * 0.6));
  return d * d * (3.0 - 2.0 * d);
}

// Opacity of the plane approximation for the water reflection.
float cloud_reflect_alpha(vec2 xz) {
  return 1.0 - exp(-6.0 * cloud_plane_thick(xz, frameTimeCounter));
}

#if CLOUD_SHADOWS > 0
// Share of the sun that passes the cloud layer above the point at camera relative position rel (1 means no shadow).
// The point is carried along the sun direction to the mid plane of the layer and looks up the same weather map as the
// march (low frequency only: CLOUD_SHADOWS 1 drops the 190 block octave), so shadows sit under the clouds. The edge
// widens with the distance to the plane and the distance to the camera. max_s is the strongest shadow. No shadow above
// the layer, at a low sun, in rain or beyond 700 blocks; it fades out from 350 blocks.
float cloud_shadow_at(vec3 rel, float max_s) {
  vec3 l = sun_dir_world();
  float dist = length(rel.xz);
  float k = smoothstep(0.1, 0.35, l.y) * (1.0 - cloud_rain()) * (1.0 - smoothstep(350.0, 700.0, dist));
  if (k <= 0.0) {
    return 1.0;
  }
  vec3 p = cameraPosition + rel;
  vec2 sl = cloud_slab();
  float mid = sl.x + 0.35 * sl.y;
  float below = 1.0 - smoothstep(mid, sl.x + sl.y, p.y);
  if (below <= 0.0) {
    return 1.0;
  }
  float dy = mid - p.y;
  vec2 xz = p.xz + l.xz * (dy / max(l.y, 0.1));
  float c = cloud_weather(xz, frameTimeCounter, CLOUD_SHADOWS > 1).x;
  float soft = 0.2 + 0.25 * saturate(abs(dy) / sl.y) + 0.15 * saturate(dist / 2000.0);
  return 1.0 - max_s * smoothstep(0.03, 0.03 + soft, c) * below * k;
}

// Ground shadow on the direct sun term. At most 0.6, so clear sun always keeps 40 percent.
float cloud_ground_shadow(vec3 rel) {
  return cloud_shadow_at(rel, 0.6);
}
#endif

float cloud_ign() {
#ifdef STAGE_FRAGMENT
#ifdef CLOUD_JITTER_FRAME
  float bn = texelFetch(noisetex, ivec2(gl_FragCoord.xy) & ivec2(255), 0).r;
  return fract(bn + 0.61803399 * float(CLOUD_JITTER_FRAME % 1024));
#else
  return fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
#endif
#else
  return 0.5;
#endif
}

// Color of the sun after its path through a clean atmosphere: the blue loses most at a long path, so the light turns
// yellow, orange and red as the sun sinks. Largest channel is 1. CLOUD_SUN_TINT is the exponent, 0 gives white.
vec3 cloud_sun_tint(float mu) {
  float m0 = max(mu, 0.02);
  float m = 1.0 / (m0 + 0.50572 * pow(degrees(asin(min(m0, 1.0))) + 6.07995, -1.6364));
  vec3 t = exp(-vec3(0.10, 0.17, 0.32) * m);
  return pow(t / t.r, vec3(CLOUD_SUN_TINT));
}

// Light colors shared by all tiers. Returns the sun or moon direction in ld and its color in sun_c, true if it is day.
// SUNSET_WARMTH adds a golden pull for a low sun on top of the physical tint.
bool cloud_light(out vec3 ld, out vec3 sun_c) {
  vec3 s = sun_dir_world();
  bool is_day = smoothstep(-0.12, 0.2, s.y) > 0.5;
  ld = is_day ? s : -s;
  if (is_day) {
    sun_c = cloud_sun_tint(ld.y) * (2.0 * CLOUD_SUN_STRENGTH * mix(0.55, 1.0, smoothstep(0.0, 0.3, ld.y)));
    float warm = SUNSET_WARMTH * smoothstep(-0.05, 0.05, ld.y) * (1.0 - smoothstep(0.12, 0.4, ld.y));
    sun_c *= mix(vec3(1.0), vec3(1.0, 0.74, 0.48), saturate(0.45 * warm));
  } else {
    sun_c = vec3(0.55, 0.68, 1.0) * 0.05 * CLOUD_MOON_GAIN * moon_phase_scale() * NIGHT_BRIGHTNESS;
  }
  return is_day;
}

// Final grading shared by all tiers: haze for distant clouds, the night luma cap, rain desaturation.
vec3 cloud_finish(vec3 rgb, float dist, vec3 dir, vec3 sky, bool is_day) {
  vec3 lin;
  vec3 t = fog_scatter(dist, dir, fog_color_at(dir), lin);
  rgb = rgb * t + lin;
  if (!is_day) {
    // Soft knee instead of a hard min: a hard cap makes thick cloud a flat plateau with a step at its edge.
    float cap = CLOUD_NIGHT_CAP * luma(sky) + 0.004;
    rgb *= pow(1.0 + pow(luma(rgb) / cap, 3.0), -1.0 / 3.0);
  }
  return mix(rgb, vec3(luma(rgb) * 0.8), cloud_rain() * 0.5);
}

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
  bool is_day = cloud_light(ld, sun_c);
  vec2 lxz = ld.xz * inversesqrt(max(dot(ld.xz, ld.xz), 0.0001));
  float cosl = dot(dir, ld);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y) * (1.0 - cloud_rain() * 0.9);
  float tl = 0.5 * (cloud_plane_thick(hit + lxz * 28.0, time) + cloud_plane_thick(hit + lxz * 70.0, time));
  float ls = exp(-tl * 5.0) * 0.8 + exp(-thick * 2.5) * 0.2;
  float ph = mix(fog_hg(cosl, 0.62), fog_hg(cosl, -0.25), 0.22);
  float lining = fog_hg(max(cosl, 0.0), 0.7) * (1.0 - thick) * (1.0 - cloud_rain()) * 0.12;
  float powder = mix(1.0, 1.0 - exp(-thick * 7.0), 0.7 * (1.0 - smoothstep(0.6, 0.95, cosl)));

  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  float lu = luma(sky_up);
  vec3 amb_top = (mix(vec3(lu), sky_up, 0.9) * mix(1.0, 0.55, cloud_rain()) + 0.004);
  vec3 amb = amb_top * mix(0.3, 1.0, pow(saturate(1.0 - thick), 1.3) * 0.7 + 0.3 * (1.0 - thick));
  vec3 rgb = amb + sun_c * (ls * ph * 0.5 * powder + lining) * sun_vis;
  rgb = cloud_finish(rgb, t, dir, sky, is_day);
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#else

// CLOUD_STEPS is the number of samples that the whole span would get without skipping or shrinking. CLOUD_MAX_ITERS
// bounds the loop (dense cloud shrinks the step, so more iterations than CLOUD_STEPS can run).
#if CLOUD_QUALITY >= 2
const int CLOUD_STEPS = 22;
const int CLOUD_MAX_ITERS = 30;
const int CLOUD_LIGHT_TAPS = 5;
const int CLOUD_MS_OCTAVES = 4;
#else
const int CLOUD_STEPS = 12;
const int CLOUD_MAX_ITERS = 16;
const int CLOUD_LIGHT_TAPS = 3;
const int CLOUD_MS_OCTAVES = 3;
#endif
const float CLOUD_SPACING = 1.7;
const float CLOUD_SKIP_LEN = 240.0;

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
  if (dir.y < -0.05) {
    return false;
  }
  vec2 sl = cloud_slab();
  float y0 = sl.x;
  float y1 = y0 + sl.y;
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
  if (cy < y0) {
    if (!hit_i || !hit_o) {
      return false;
    }
    t0 = ihi;
    t1 = ohi;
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
    if (hit_i && ilo > 0.0) {
      t1 = ilo;
    }
  }
  t0 = max(t0, 0.0);
  if (t1 <= t0 || t0 > 4200.0) {
    return false;
  }
  t1 = min(min(t1, t0 + 1500.0), 4200.0);
  return true;
}

// Phase value of one multiple scattering octave, 1 is isotropic. k shrinks the asymmetry per octave. A tight forward
// lobe gives the glow around the sun, a wide one the body, a backward one lifts the side facing away. The cap keeps one
// bright texel from blooming after the upsample.
float cloud_phase(float cs, float k) {
  float fwd = mix(fog_hg(cs, 0.60 * k), fog_hg(cs, 0.90 * k), 0.25);
  return min(mix(fwd, fog_hg(cs, -0.35 * k), 0.20), 24.0);
}

// Returns premultiplied cloud color in rgb and the transmittance in a (1 means no cloud). sky is sky_radiance(dir) with
// the horizon haze. Tiers 1 and 2: raymarch through the cloud slab. The sun light that reaches a sample comes from
// quadratically spaced taps toward the sun and four multiple scattering octaves (each octave scales the scattering,
// the extinction and the phase asymmetry by 0.5). On top: a powder term, a silver rim where the cloud is thin, a small
// translucency term for thick cores, sky ambient with a vertical gradient and a ground bounce for the base.
vec4 cloud_main(vec3 dir, vec3 sky) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float t0;
  float t1;
  if (!cloud_span(dir, t0, t1)) {
    return none;
  }
#if CLOUD_DEBUG == 6
  {
    vec3 pm = cameraPosition + dir * (0.5 * (t0 + t1));
    return vec4(vec3(cloud_weather4(pm.xz, frameTimeCounter, true).w * 0.4 + 0.0001), 0.0);
  }
#endif
  vec2 sl = cloud_slab();
  float y1 = sl.x + sl.y;
  float cy = cameraPosition.y;
  bool inside = cy > sl.x && cy < y1;

  float time = frameTimeCounter;
  vec2 org = cameraPosition.xz;

  vec3 ld;
  vec3 sun_c;
  bool is_day = cloud_light(ld, sun_c);
  float day = smoothstep(-0.12, 0.2, sun_dir_world().y);
  float nm = mix(CLOUD_NIGHT_THIN, 1.0, day);
  float cosl = dot(dir, ld);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y) * (1.0 - cloud_rain() * 0.9);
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
  float powder_k = 1.0 - smoothstep(0.6, 0.95, cosl);
  float lp_len = clamp(sl.y / max(ld.y, 0.15), 100.0, 520.0);
  vec4 phv = vec4(cloud_phase(cosl, 1.0), cloud_phase(cosl, 0.5), cloud_phase(cosl, 0.25), cloud_phase(cosl, 0.125));
  const vec3 EXT = vec3(0.96, 1.0, 1.06);

  float jit = cloud_ign();
  float trans = 1.0;
  float od_view = 0.0;
  float od_light = 0.0;
  float od_up = 0.0;
  float dbg_l = 0.0;
  float dbg_u = 0.0;
  float dmax = 0.0;
  int n_lit = 0;
  vec3 acc = vec3(0.0);
  float hit_t = 0.0;
  float span = t1 - t0;
  float du0 = 1.0 / (float(CLOUD_STEPS) * mix(0.55, 1.0, smoothstep(250.0, 1100.0, span)));
  float u = jit * du0;
  for (int i = 0; i < CLOUD_MAX_ITERS; i++) {
    if (u >= 1.0) {
      break;
    }
    float tt = t0 + span * pow(u, CLOUD_SPACING);
    vec3 p = vec3(org.x, cy, org.y) + dir * tt;
    float fp = tt * CLOUD_PIXEL_ANGLE;
    float hf;
    float skip;
    float d = cloud_density(p, time, fp, 1, hf, skip);
    if (inside) {
      d *= smoothstep(0.0, 24.0, tt);
    }
    dmax = max(dmax, d);

    // The sample stands for the interval up to the next one. The step is shorter in dense cloud and up to 2 times as
    // long where the weather map says the sky is empty, but never longer than CLOUD_SKIP_LEN (or a normal step, if
    // that is longer).
    float sc = d > 0.0003 ? mix(1.0, 0.8, saturate(d / 0.04)) : skip;
    if (od_view > 2.5 && d > 0.0003) {
      sc = 1.4;
    }
    float u_next = min(u + du0 * sc, 1.0);
    float t_next = u_next >= 1.0 ? t1 : t0 + span * pow(u_next, CLOUD_SPACING);
    if (sc > 1.0) {
      float t_one = t0 + span * pow(min(u + du0, 1.0), CLOUD_SPACING);
      float t_cap = max(t_one, tt + CLOUD_SKIP_LEN);
      if (t_next > t_cap) {
        t_next = t_cap;
        u_next = pow(max(t_cap - t0, 0.0) / span, 1.0 / CLOUD_SPACING);
      }
    }
    float dtl = t_next - tt;
    u = u_next;
    if (d <= 0.0003) {
      continue;
    }
    float ext = d * dtl * nm;
    float tr = exp(-ext);

    // The light optical depth is measured on every second step that holds enough cloud and reused in between (zero
    // before the first measurement). The taps use the coarse weather map and only the first detail octave.
    if (ext > 0.03) {
      if (sun_vis > 0.01 && (n_lit % (od_view > 2.0 ? 5 : 4)) == 0) {
        od_light = 0.0;
        for (int k = 0; k < CLOUD_LIGHT_TAPS; k++) {
          float kf = float(k);
          float nl = float(CLOUD_LIGHT_TAPS);
          vec3 lp = p + ld * (lp_len * pow((kf + 0.25 + 0.5 * jit) / nl, 2.0));
          if (cloud_alt(lp) > y1) {
            break;
          }
          float tap_hf;
          float tap_skip;
          od_light += cloud_density(lp, time, fp, 0, tap_hf, tap_skip) * (lp_len * (2.0 * kf + 1.0) / (nl * nl));
        }
      }
#if CLOUD_QUALITY >= 2
      if ((n_lit % (od_view > 2.0 ? 5 : 4)) == 0) {
        float up_hf;
        float up_skip;
        od_up = cloud_density(p + vec3(0.0, 140.0, 0.0), time, fp, 0, up_hf, up_skip) * 140.0;
      }
#endif
      n_lit++;
    }
#if CLOUD_QUALITY < 2
    od_up = d * nm * (1.0 - hf) * 260.0;
#endif
    float odl = od_light * nm;
    float od = odl + 0.5 * ext;

    vec3 ls = vec3(0.0);
    float a_k = 1.0;
    float b_k = 1.0;
    for (int o = 0; o < CLOUD_MS_OCTAVES; o++) {
      float pwd = o == 0 ? mix(1.0, 1.0 - exp(-1.5 * ext - 25.0 * d), 0.5 * powder_k) : 1.0;
      ls += a_k * phv[o] * pwd * exp(-b_k * od * EXT);
      a_k *= 0.5;
      b_k *= CLOUD_MS_ATTEN;
    }
    float thin = 1.0 - smoothstep(0.08, 0.6, d / CLOUD_SIGMA);
    vec3 rim = sun_c * (CLOUD_RIM * min(phv.x, 8.0) * thin * exp(-0.3 * odl));
    vec3 deep = sun_c * (0.05 * exp(-0.1 * odl));
    float sky_occ = mix(CLOUD_AMBIENT_FLOOR, 1.0, exp(-0.35 * od_up));
    vec3 amb = mix(amb_low, amb_top, pow(hf, 0.8)) * mix(CLOUD_SHADE_COOL, vec3(1.0), sky_occ) * (sky_occ * CLOUD_AMBIENT) +
                ground * ((1.0 - hf) * 0.6);
    if (!is_day) {
      amb += sun_c * (CLOUD_MOON_AMBIENT * sky_occ);
    }
    amb *= mix(0.7, 1.5, thin) * (1.0 - 0.3 * cloud_rain() * (1.0 - hf));
    vec3 l = amb + sun_vis * (sun_c * ls * CLOUD_LIGHT_GAIN + rim + deep);
    l = mix(l, vec3(luma(l) * 0.85), CLOUD_THICK_GREY * saturate(d / CLOUD_SIGMA) * saturate(odl * 0.25));
    acc += trans * (1.0 - tr) * l;
    if (hit_t == 0.0) {
      hit_t = tt;
      dbg_l = exp(-odl);
      dbg_u = sky_occ;
    }
    od_view += ext;
    trans *= tr;
    if (trans < 0.1) {
      acc += trans * l;
      trans = 0.0;
      break;
    }
  }
  float a = 1.0 - trans;
  if (a < 0.003) {
    return none;
  }
#if CLOUD_DEBUG == 1
  return vec4(vec3(saturate(dmax / CLOUD_SIGMA)) * 0.2 + 0.0001, 0.0);
#elif CLOUD_DEBUG == 2
  return vec4(vec3(saturate(od_view * 0.1)) * 0.2 + 0.0001, 0.0);
#elif CLOUD_DEBUG == 7
  return vec4(vec3(dbg_l) * 0.4 + 0.0001, 0.0);
#elif CLOUD_DEBUG == 8
  return vec4(vec3(dbg_u) * 0.4 + 0.0001, 0.0);
#endif
  vec3 rgb = cloud_finish(acc / a, hit_t > 0.0 ? hit_t : t0, dir, sky, is_day);
  float fade = smoothstep(-0.02, 0.02, dir.y) * (1.0 - smoothstep(3000.0, 4200.0, hit_t));
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#endif

// Thin high wisps: one plane 700 blocks above the cloud base, stretched along the wind, very low opacity. No volume
// cost. Fades out in rain and near the horizon (where the plane is thousands of blocks away). Premultiplied like
// cloud_main.
vec4 cloud_wisps(vec3 dir, vec3 sky) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float ay = dir.y;
  float rk = cloud_rain_k();
  if (ay < 0.08 || rk >= 1.0) {
    return none;
  }
  float h = cloud_base_y() + 700.0 - cameraPosition.y;
  if (h <= 0.0) {
    return none;
  }
  float t = h / ay;
  vec2 q = CLOUD_R15 * (cameraPosition.xz + dir.xz * t + cloud_wind(frameTimeCounter * 1.6));
  float ny = q.y / 330.0 + 0.6 * cloud_vnoise2(vec2(q.x / 1100.0 + 2.2, q.y / 900.0));
  float nx = q.x / 2600.0;
  float n = 0.55 * cloud_vnoise2(vec2(nx + 1.3, ny)) + 0.3 * cloud_vnoise2(vec2(nx * 2.3 + 3.7, ny * 2.1)) +
            0.15 * cloud_vnoise2(vec2(nx * 5.1 + 8.1, ny * 4.3));
  float a = smoothstep(0.52, 0.8, n) * 0.25 * (1.0 - rk) * smoothstep(0.08, 0.2, ay);
  if (a < 0.004) {
    return none;
  }
  vec3 ld;
  vec3 sun_c;
  bool is_day = cloud_light(ld, sun_c);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y);
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb = mix(vec3(luma(sky_up)), sky_up, 0.75) * 0.9 + 0.004;
  float ph = 0.5 + 0.25 * min(fog_hg(dot(dir, ld), 0.3), 4.0);
  vec3 rgb = amb + sun_c * (sun_vis * ph * 0.5);
  rgb = cloud_finish(rgb, min(t, 2500.0), dir, sky, is_day);
  return vec4(rgb * a, 1.0 - a);
}

#if CLOUD_QUALITY > 0 && CLOUD_HF
#include "/include/sky/clouds_hf.glsl"
#endif

// Returns premultiplied cloud color in rgb and the transmittance in a (1 means no cloud): the volume in front of the
// wisps.
vec4 cloud_layer(vec3 dir, vec3 sky) {
#if CLOUD_QUALITY > 0 && CLOUD_HF
  vec4 c = cloud_hf_main(dir, sky);
#else
  vec4 c = cloud_main(dir, sky);
#endif
  vec4 w = cloud_wisps(dir, sky);
  return vec4(c.rgb + c.a * w.rgb, c.a * w.a);
}

#endif

#if !defined(CLOUDS_ACTIVE) || CLOUD_SHADOWS == 0
float cloud_shadow_at(vec3 rel, float max_s) {
  return 1.0;
}

float cloud_ground_shadow(vec3 rel) {
  return 1.0;
}
#endif

#endif

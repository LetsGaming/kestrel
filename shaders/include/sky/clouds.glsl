#ifndef INCLUDE_CLOUDS
#define INCLUDE_CLOUDS 1

#include "/include/sky/fog.glsl"

// Internal diagnosis switch, not a menu option. 0 off. 1 density only (grey). 2 view optical depth (grey, 1 at depth 10).
// 3 history weight of the accumulation (set in deferred_clouds). 4 no detail erosion (mean erosion everywhere).
// 5 the march jitter value (grey; with accumulation on it must average to flat grey, a visible static pattern means the
// jitter does not change per frame). 6 raw weather map R, 7 coverage after the threshold, 8 raw shape fetch R, all taken
// at the middle of the slab span (grey 0.4 at value 1, dark red when a value is above 1, which a valid texture never
// gives). Debug greys replace the sky behind them (transmittance 0).
#ifndef CLOUD_DEBUG
#define CLOUD_DEBUG 0
#endif

#if DIMENSION == 0 && CLOUDS_AMOUNT > 0 && !defined(LOD_PATH)
#define CLOUDS_ACTIVE 1
uniform float cloudHeight;
#if CLOUD_QUALITY > 0 && CLOUD_RES == 2
#define CLOUD_HALF_RES 1
#endif
#endif

#ifdef CLOUDS_ACTIVE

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

// Baked noise (tools/gen_cloud_noise.mjs), see docs/research/CLOUDS_V8_SHAPE.md. cloud_noise_w is a 256 x 256 RGBA
// weather map that wraps every 8192 blocks: R coverage mass, G cloud type, B cirrus streaks, A fine coverage octave.
// The volume lookups need CLOUD_QUALITY > 0: a 64 cubed shape and a 32 cubed detail 3D texture, or with
// CLOUD_NOISE_2D 1 the same data as two 8 x 4 slice atlases (32 slices of 32 x 32 texels with a wrapped border).
uniform sampler2D cloud_noise_w;
#if CLOUD_QUALITY > 0
#if CLOUD_NOISE_2D == 1
uniform sampler2D cloud_noise_s2;
uniform sampler2D cloud_noise_d2;
#else
uniform sampler3D cloud_noise_s;
uniform sampler3D cloud_noise_d;
#endif
#endif

const float CLOUD_WEATHER_PERIOD = 8192.0;
const float CLOUD_SHAPE_PERIOD = 1920.0;
const float CLOUD_DETAIL_PERIOD = 192.0;

// Bilinear lookup of the weather map with wrap, by hand so that neither the filter nor the wrap mode of the loaded
// texture matters. uv is in periods.
vec4 cloud_tex_w(vec2 uv) {
  vec2 f = fract(uv) * 256.0 - 0.5;
  vec2 fi = floor(f);
  vec2 fr = f - fi;
  ivec2 i0 = ivec2(fi) & 255;
  ivec2 i1 = (i0 + 1) & 255;
  vec4 a = texelFetch(cloud_noise_w, i0, 0);
  vec4 b = texelFetch(cloud_noise_w, ivec2(i1.x, i0.y), 0);
  vec4 c = texelFetch(cloud_noise_w, ivec2(i0.x, i1.y), 0);
  vec4 d = texelFetch(cloud_noise_w, i1, 0);
  return mix(mix(a, b, fr.x), mix(c, d, fr.x), fr.y);
}

#if CLOUD_QUALITY > 0
#if CLOUD_NOISE_2D == 1
// u in 0 to 1 over the period. Tiles are 34 pixels (32 plus the border), the atlas is 272 x 136.
vec4 cloud_atlas(sampler2D tex, vec3 u) {
  float z = u.z * 32.0 - 0.5;
  float z0 = floor(z);
  float s0 = mod(z0, 32.0);
  float s1 = mod(z0 + 1.0, 32.0);
  vec2 xy = u.xy * 32.0 + 1.0;
  vec2 o0 = vec2(mod(s0, 8.0), floor(s0 / 8.0)) * 34.0;
  vec2 o1 = vec2(mod(s1, 8.0), floor(s1 / 8.0)) * 34.0;
  vec2 isz = vec2(1.0 / 272.0, 1.0 / 136.0);
  return mix(textureLod(tex, (o0 + xy) * isz, 0.0), textureLod(tex, (o1 + xy) * isz, 0.0), z - z0);
}
#endif

// Shape: R Perlin-Worley, G B A Worley at 4, 8 and 16 cells per period. u is in periods.
vec4 cloud_tex_shape(vec3 u) {
#if CLOUD_NOISE_2D == 1
  return cloud_atlas(cloud_noise_s2, fract(u));
#else
  return textureLod(cloud_noise_s, fract(u), 0.0);
#endif
}

// Detail: R G B Worley at 3, 6 and 12 cells per period, A billow.
vec4 cloud_tex_detail(vec3 u) {
#if CLOUD_NOISE_2D == 1
  return cloud_atlas(cloud_noise_d2, fract(u));
#else
  return textureLod(cloud_noise_d, fract(u), 0.0);
#endif
}
#endif

// Wind frame turned 15 degrees, and a 37 degree turn for the detail octaves, so nothing lines up with the world axes.
const mat2 CLOUD_R15 = mat2(0.96593, -0.25882, 0.25882, 0.96593);
const mat2 CLOUD_ROT = mat2(0.8, -0.6, 0.6, 0.8);

// Extinction per block at full density, the width of one half resolution pixel as an angle (the detail octaves fade out
// by it), and the first gain of the multiple scattering sum.
const float CLOUD_SIGMA = 0.05;
const float CLOUD_PIXEL_ANGLE = 0.0045;
const float CLOUD_LIGHT_GAIN = 0.7;

vec2 cloud_wind(float t) {
  return vec2(3.0, 1.1) * t;
}

float cloud_rain_k() {
  return saturate(rainStrength * 1.7);
}

// Smooth absolute value: round lobes with a soft crease instead of a sharp one.
float cloud_sabs(float x) {
  return sqrt(x * x + 0.012);
}

// Slab of the cloud layer: x is the base height, y the full thickness. Thin cloud types only use the lower part of it.
vec2 cloud_slab() {
  return vec2(cloud_base_y() - 22.0 * rainStrength, mix(420.0, 300.0, rainStrength));
}

// Weather map at world xz. x is the cloud core measure 0 to 1 (0 is clear sky), y is a slow cloud type value (low: flat
// stratus deck, mid: cumulus, high: towering). The baked coverage channel has a flat histogram, so the threshold is the
// share of the sky that stays clear: 0.68, 0.55 and 0.10 for Few, Normal and Many (about 25, 40 and 80 percent of the
// ground under cloud once the height profile has cut the edges). fine adds the 350 block octave; the coarse map (fine
// false) has the same mean and is what the ground shadow and the light taps use. Rain lowers the threshold until the
// sky is a deck. Shared by the volume, the flat tier, the water reflection and the shadows.
vec4 cloud_weather_raw(vec2 xz, float t) {
  vec2 q = CLOUD_R15 * (xz + cloud_wind(t));
  return cloud_tex_w(q * (1.0 / CLOUD_WEATHER_PERIOD) + vec2(0.37, 0.61));
}

vec2 cloud_weather(vec2 xz, float t, bool fine) {
  vec4 n = cloud_weather_raw(xz, t);
  float w = n.r + (fine ? 0.14 * (n.a - 0.5) : 0.0);
  float rk = cloud_rain_k();
  float thr0 = CLOUDS_AMOUNT == 1 ? 0.68 : (CLOUDS_AMOUNT == 2 ? 0.55 : 0.10);
  float x = (w - mix(thr0, 0.05, rk)) * (1.0 / 0.14);
  float c = smoothstep(0.0, 1.0, x);
  c = saturate(c + rk * 0.4);
  return vec2(c, n.g);
}

#if CLOUD_QUALITY > 0
// Cloud extinction per block at world position p. hf returns the height inside the cloud, 0 at the base and 1 at its
// top. skip returns how much longer than normal the march may step from here (2 in clear sky, 1.4 in air above the
// cloud, 1 inside or next to cloud). lod 1 is the view march, lod 0 the light taps (no detail fetch).
// Shape: the baked Perlin-Worley channel remapped against the Worley octaves, cut by a threshold that falls with the
// weather core measure and rises toward the top of the cloud (round tops, flat bases). Erosion: the baked detail
// remapped out of that shape, flipped by height (ridged and wispy at the base, billowy at the top). The final ramp is
// short near the camera and widens beyond about 1500 blocks, where the detail also fades out so it cannot alias.
float cloud_density(vec3 p, float t, float fp, int lod, out float hf, out float skip) {
  hf = 0.0;
  skip = 1.0;
  vec2 sl = cloud_slab();
  float h = (p.y - sl.x) / sl.y;
  if (h < 0.0 || h > 1.0) {
    return 0.0;
  }
  vec2 cw = cloud_weather(p.xz, t, lod > 0);
  if (cw.x <= 0.002) {
    skip = 2.0;
    return 0.0;
  }
  float rk = cloud_rain_k();
  float tall = smoothstep(0.72, 0.92, cw.y);
  float flat_k = 1.0 - smoothstep(0.12, 0.38, cw.y);
  float ht = mix(mix(0.42, 0.95, tall), 0.17, flat_k);
  ht = mix(ht, 0.4, rk);
  float htop = ht * (0.55 + 0.45 * sqrt(cw.x));
  float hn = h / htop;
  if (hn > 1.0) {
    skip = 1.4;
    return 0.0;
  }
  hf = hn;
  float bot = smoothstep(0.0, 16.0 / sl.y, h);

  vec2 wnd = cloud_wind(t);
  vec2 r = CLOUD_ROT * (p.xz + wnd);
  float py = p.y + t * 0.4;
  vec4 sh = cloud_tex_shape(vec3(r.x, py, r.y) * (1.0 / CLOUD_SHAPE_PERIOD) + vec3(0.13, 0.29, 0.71));
  float wf = dot(sh.gba, vec3(0.625, 0.25, 0.125));
  float shape = saturate((sh.r - 0.55 * wf) / (1.0 - 0.55 * wf));
  float thr = max(0.0, (1.0 - cw.x) * 0.85 + 0.45 * smoothstep(0.35, 1.0, hn) - 0.1 * (1.0 - smoothstep(0.0, 0.3, hn)));
  float d0 = saturate((shape - thr) * 2.2) * bot;
  if (d0 <= 0.01) {
    skip = 1.2;
    return 0.0;
  }

  float de = 0.5;
#if CLOUD_DEBUG != 4
  if (lod > 0) {
    vec4 dt = cloud_tex_detail(vec3(r.x, py, r.y) * (1.0 / CLOUD_DETAIL_PERIOD) + vec3(0.5, 0.2, 0.9));
#if CLOUD_OCTAVES >= 3
    vec3 wv = mix(vec3(0.625, 0.25, 0.125), vec3(1.0, 0.0, 0.0), smoothstep(4.0, 14.0, fp));
#else
    vec3 wv = mix(vec3(0.7, 0.3, 0.0), vec3(1.0, 0.0, 0.0), smoothstep(4.0, 14.0, fp));
#endif
    float wd = dot(dt.rgb, wv);
#if CLOUD_OCTAVES >= 4
    wd = mix(wd, dt.a, 0.3);
#endif
    de = mix(mix(wd, 1.0 - wd, smoothstep(0.15, 0.55, hn)), 0.5, smoothstep(14.0, 40.0, fp));
  }
#endif
  float ea = 0.55 * (0.7 + 0.5 * hn) * (1.0 - 0.45 * rk);
  float er = de * ea;
  float d1 = saturate((d0 - er) / max(1.0 - er, 0.2));
  float sw = 0.06 + 0.55 * smoothstep(6.0, 16.0, fp);
  return smoothstep(0.0, sw, d1) * CLOUD_SIGMA * (1.0 + 1.2 * rk);
}
#endif

// Thickness 0 to 1 of the flat cloud plane at world xz: the weather map with a 2D billow erosion. Used by tier 0 and by
// the water reflection.
float cloud_plane_thick(vec2 xz, float t) {
  vec2 cw = cloud_weather(xz, t, true);
  if (cw.x <= 0.002) {
    return 0.0;
  }
  vec2 q = CLOUD_ROT * (CLOUD_R15 * (xz + cloud_wind(t)));
  float n = 0.5 * cloud_sabs(2.0 * cloud_vnoise2(q * (1.0 / 90.0) + vec2(6.6, 1.1)) - 1.0) +
            0.3 * cloud_vnoise2(vec2(q.y, -q.x) * (1.0 / 40.0) + vec2(1.7, 0.3)) +
            0.2 * cloud_vnoise2(q * (1.0 / 18.0) + vec2(4.1, 2.3));
  float d = saturate(cw.x * 1.5 - 0.1 + (n - 0.4) * 0.9 * (1.0 - rainStrength * 0.6));
  return d * d * (3.0 - 2.0 * d);
}

// Opacity of the plane approximation for the water reflection.
float cloud_reflect_alpha(vec2 xz) {
  return 1.0 - exp(-6.0 * cloud_plane_thick(xz, frameTimeCounter));
}

#if CLOUD_SHADOWS > 0
// Share of the sun that passes the cloud layer above the point at camera relative position rel (1 means no shadow).
// The point is carried along the sun direction to the mid plane of the layer and looks up the same weather map as the
// march (low frequency only: CLOUD_SHADOWS 1 drops the 350 block octave), so shadows sit under the clouds. The edge
// widens with the distance to the plane and the distance to the camera. max_s is the strongest shadow. No shadow above
// the layer, at a low sun, in rain or beyond 700 blocks; it fades out from 350 blocks.
float cloud_shadow_at(vec3 rel, float max_s) {
  vec3 l = sun_dir_world();
  float dist = length(rel.xz);
  float k = smoothstep(0.1, 0.35, l.y) * (1.0 - rainStrength) * (1.0 - smoothstep(350.0, 700.0, dist));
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
  return fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))) +
               0.61803399 * float(CLOUD_JITTER_FRAME % 64));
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
  bool is_day = s.y > -0.05;
  ld = is_day ? s : -s;
  if (is_day) {
    sun_c = cloud_sun_tint(ld.y) * (2.0 * CLOUD_SUN_STRENGTH * mix(0.8, 1.0, smoothstep(0.0, 0.3, ld.y)));
    float warm = SUNSET_WARMTH * smoothstep(-0.06, 0.03, ld.y) * (1.0 - smoothstep(0.12, 0.4, ld.y));
    sun_c *= mix(vec3(1.0), vec3(1.0, 0.62, 0.38), saturate(0.8 * warm));
  } else {
    sun_c = vec3(0.55, 0.68, 1.0) * 0.05 * moon_phase_scale() * NIGHT_BRIGHTNESS;
  }
  return is_day;
}

// Final grading shared by all tiers: haze for distant clouds, the night luma cap, rain desaturation.
vec3 cloud_finish(vec3 rgb, float dist, vec3 dir, vec3 sky, bool is_day) {
  vec3 lin;
  vec3 t = fog_scatter(dist, dir, fog_color_at(dir), lin);
  rgb = rgb * t + lin;
  if (!is_day) {
    rgb *= min(1.0, (1.6 * luma(sky) + 0.004) / max(luma(rgb), 0.00001));
  }
  return mix(rgb, vec3(luma(rgb) * 0.8), rainStrength * 0.5);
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
  float sun_vis = smoothstep(-0.05, 0.18, ld.y) * (1.0 - rainStrength * 0.9);
  float tl = 0.5 * (cloud_plane_thick(hit + lxz * 28.0, time) + cloud_plane_thick(hit + lxz * 70.0, time));
  float ls = exp(-tl * 5.0) * 0.8 + exp(-thick * 2.5) * 0.2;
  float ph = mix(fog_hg(cosl, 0.62), fog_hg(cosl, -0.25), 0.22);
  float lining = fog_hg(max(cosl, 0.0), 0.7) * (1.0 - thick) * (1.0 - rainStrength) * 0.12;
  float powder = mix(1.0, 1.0 - exp(-thick * 7.0), 0.7 * (1.0 - smoothstep(0.6, 0.95, cosl)));

  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  float lu = luma(sky_up);
  vec3 amb_top = (mix(vec3(lu), sky_up, 0.9) * mix(1.0, 0.55, rainStrength) + 0.004);
  vec3 amb = amb_top * mix(0.3, 1.0, pow(saturate(1.0 - thick), 1.3) * 0.7 + 0.3 * (1.0 - thick));
  vec3 rgb = amb + sun_c * (ls * ph * 0.5 * powder + lining) * sun_vis;
  rgb = cloud_finish(rgb, t, dir, sky, is_day);
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#else

// CLOUD_STEPS is the number of samples that the whole span would get without skipping or shrinking. CLOUD_MAX_ITERS
// bounds the loop (dense cloud shrinks the step, so more iterations than CLOUD_STEPS can run).
#if CLOUD_QUALITY >= 2
const int CLOUD_STEPS = 32;
const int CLOUD_MAX_ITERS = 42;
const int CLOUD_LIGHT_TAPS = 6;
#else
const int CLOUD_STEPS = 24;
const int CLOUD_MAX_ITERS = 32;
const int CLOUD_LIGHT_TAPS = 5;
#endif
const float CLOUD_SPACING = 1.7;
const float CLOUD_SKIP_LEN = 220.0;

// Distance range [t0, t1] where the ray crosses the cloud slab. False when it never does (looking at the ground from
// below the slab, along the horizon, or only beyond the far limit).
bool cloud_span(vec3 dir, out float t0, out float t1) {
  t0 = 0.0;
  t1 = 0.0;
  if (abs(dir.y) < 0.01) {
    return false;
  }
  vec2 sl = cloud_slab();
  float y0 = sl.x;
  float y1 = y0 + sl.y;
  float cy = cameraPosition.y;
  float ta = (y0 - cy) / dir.y;
  float tb = (y1 - cy) / dir.y;
  t0 = min(ta, tb);
  t1 = max(ta, tb);
  if (cy > y0 && cy < y1) {
    t0 = 0.0;
    t1 = dir.y > 0.0 ? tb : ta;
  }
  t0 = max(t0, 0.0);
  if (t1 <= 0.0 || t0 > 4200.0) {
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
  float ay = abs(dir.y);
  float t0;
  float t1;
  if (!cloud_span(dir, t0, t1)) {
    return none;
  }
#if CLOUD_DEBUG >= 6
  {
    // Values at the middle of the slab span. Red means the value is above 1, which a valid texture never gives.
    vec3 pm = vec3(cameraPosition.x, cameraPosition.y, cameraPosition.z) + dir * (0.5 * (t0 + t1));
    float v = 0.0;
#if CLOUD_DEBUG == 6
    v = cloud_weather_raw(pm.xz, frameTimeCounter).r;
#elif CLOUD_DEBUG == 7
    v = cloud_weather(pm.xz, frameTimeCounter, true).x;
#else
    vec2 rr = CLOUD_ROT * pm.xz;
    v = cloud_tex_shape(vec3(rr.x, pm.y, rr.y) * (1.0 / CLOUD_SHAPE_PERIOD)).r;
#endif
    return vec4(v > 1.0001 ? vec3(0.4, 0.0, 0.0) : vec3(v * 0.4 + 0.0001), 0.0);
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
  float cosl = dot(dir, ld);
  float sun_vis = smoothstep(-0.07, 0.08, ld.y) * (1.0 - rainStrength * 0.9);
  float golden = is_day ? (1.0 - smoothstep(0.1, 0.45, ld.y)) * (1.0 - rainStrength) : 0.0;
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb_sky = mix(vec3(luma(sky_up)), sky_up, 0.9);
  vec3 amb_top = amb_sky * mix(1.0, 0.55, rainStrength) + 0.004;
  vec3 amb_low = amb_top;
  vec3 ground = vec3(0.0);
  if (is_day) {
    vec3 side = sky_radiance(normalize(vec3(ld.x, 0.12, ld.z)));
    amb_low = mix(amb_sky, side, 0.7 * (1.0 - smoothstep(0.1, 0.5, ld.y)) * day) * mix(1.0, 0.55, rainStrength) + 0.004;
    ground = vec3(0.22, 0.24, 0.20) * sun_c * (0.5 * max(ld.y, 0.1) * day * (1.0 - 0.7 * rainStrength));
  }
  float powder_k = 1.0 - smoothstep(0.6, 0.95, cosl);
  float lp_len = clamp(sl.y / max(ld.y, 0.15), 100.0, 450.0);
  vec4 phv = vec4(cloud_phase(cosl, 1.0), cloud_phase(cosl, 0.5), cloud_phase(cosl, 0.25), cloud_phase(cosl, 0.125));
  const vec3 EXT = vec3(0.96, 1.0, 1.06);

  float jit = cloud_ign();
  float trans = 1.0;
  float od_view = 0.0;
  float od_light = 0.0;
  float od_up = 0.0;
  float od_dn = 0.0;
  float dmax = 0.0;
  int n_lit = 0;
  vec3 acc = vec3(0.0);
  float hit_t = 0.0;
  float span = t1 - t0;
  float du0 = 1.0 / float(CLOUD_STEPS);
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
    float ext = d * dtl;
    float tr = exp(-ext);

    // The light optical depth is measured on every second step that holds enough cloud and reused in between (zero
    // before the first measurement). The taps use the coarse weather map and no detail fetch. One more tap looks up
    // for the sky light that the cloud above blocks and one down for the ground bounce that the cloud below blocks.
    if (ext > 0.03) {
      if ((n_lit & 1) == 0) {
        od_light = 0.0;
        for (int k = 0; k < CLOUD_LIGHT_TAPS; k++) {
          float kf = float(k);
          float nl = float(CLOUD_LIGHT_TAPS);
          vec3 lp = p + ld * (lp_len * pow((kf + 0.25 + 0.5 * jit) / nl, 2.0));
          if (lp.y > y1) {
            break;
          }
          float tap_hf;
          float tap_skip;
          od_light += cloud_density(lp, time, fp, 0, tap_hf, tap_skip) * (lp_len * (2.0 * kf + 1.0) / (nl * nl));
        }
        float amb_hf;
        float amb_skip;
        od_up = cloud_density(p + vec3(0.0, 120.0, 0.0), time, fp, 0, amb_hf, amb_skip) * 120.0;
        od_dn = cloud_density(p - vec3(0.0, 80.0, 0.0), time, fp, 0, amb_hf, amb_skip) * 80.0;
      }
      n_lit++;
    }
    float od = od_light + 0.5 * ext;

    vec3 ls = vec3(0.0);
    float a_k = 1.0;
    float b_k = 1.0;
    for (int o = 0; o < 4; o++) {
      float pwd = o == 0 ? mix(1.0, 1.0 - exp(-1.5 * ext - 25.0 * d), 0.5 * powder_k) : 1.0;
      ls += a_k * phv[o] * pwd * exp(-b_k * od * EXT);
      a_k *= 0.5;
      b_k *= 0.5;
    }
    float thin = 1.0 - smoothstep(0.08, 0.6, d / CLOUD_SIGMA);
    vec3 rim = sun_c * ((0.4 + 0.5 * golden) * min(phv.x, 10.0) * thin * exp(-0.3 * od_light));
    vec3 deep = sun_c * (0.05 * exp(-0.1 * od_light));
    float ao_up = exp(-0.35 * od_up);
    float ao_dn = exp(-0.35 * od_dn);
    float occl = mix(0.4, 1.0, ao_up);
    vec3 amb = mix(amb_low, amb_top, pow(saturate(hf), 0.8)) * occl +
               ground * ((1.0 - saturate(hf)) * 0.6 * mix(0.4, 1.0, ao_dn)) +
               sun_c * (0.1 * golden * (1.0 - saturate(hf)));
    vec3 lift = sun_c * (0.06 * (1.0 - ao_up) * exp(-0.06 * od_light));
    vec3 l = amb + sun_vis * (sun_c * ls * CLOUD_LIGHT_GAIN + rim + deep + lift);
    acc += trans * (1.0 - tr) * l;
    if (hit_t == 0.0) {
      hit_t = tt;
    }
    od_view += ext;
    trans *= tr;
    if (trans < 0.03) {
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
#endif
  vec3 rgb = cloud_finish(acc / a, hit_t > 0.0 ? hit_t : t0, dir, sky, is_day);
  float fade = smoothstep(0.01, 0.05, ay);
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#endif

// Cirrus shell: one plane 700 blocks above the cloud base, a single streak lookup in the baked weather map (channel B,
// long along the wind) after a domain warp from two more channels. Very low opacity and no volume cost. Fades out in
// rain and near the horizon (where the plane is thousands of blocks away). Premultiplied like cloud_main.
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
  vec2 uv = q * (1.0 / CLOUD_WEATHER_PERIOD);
  vec2 warp = cloud_tex_w(uv * 0.5 + vec2(0.71, 0.13)).ga - 0.5;
  float n = cloud_tex_w(uv + 0.09 * warp + vec2(0.2, 0.8)).b;
  float a = smoothstep(0.6, 0.9, n) * 0.3 * (1.0 - rk) * smoothstep(0.08, 0.2, ay);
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

// Returns premultiplied cloud color in rgb and the transmittance in a (1 means no cloud): the volume in front of the
// wisps.
vec4 cloud_layer(vec3 dir, vec3 sky) {
  vec4 c = cloud_main(dir, sky);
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

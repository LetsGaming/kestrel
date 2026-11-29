#ifndef INCLUDE_WATER_VIEW
#define INCLUDE_WATER_VIEW 1

// What the camera sees under water and through water: the sky above a swimmer and the refracted scene behind a
// water surface. Include after settings.glsl and uniforms.glsl.

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/sky/sky.glsl"
#include "/include/sky/fog.glsl"
#include "/include/sky/skymap.glsl"
#ifndef LOD_PATH
#include "/include/water_slope.glsl"
#endif

// Cosine of the critical angle.
const float UW_CRIT = 0.6612;
const float UW_N = 1.333;

// Unpolarised Fresnel transmission from water to air. c is the cosine of the angle to the surface normal on the water
// side. Zero beyond the critical angle (total internal reflection).
float uw_transmission(float c) {
  float s2 = UW_N * UW_N * (1.0 - c * c);
  if (s2 >= 1.0) {
    return 0.0;
  }
  float ct = sqrt(1.0 - s2);
  float rs = (UW_N * c - ct) / (UW_N * c + ct);
  float rp = (c - UW_N * ct) / (c + UW_N * ct);
  return 1.0 - 0.5 * (rs * rs + rp * rp);
}

// The window edge is the Fresnel transmission averaged over the tilt of the surface, not a tuned smooth step. The tilt is
// gaussian with standard deviation sigma (radians), so the edge widens by itself with rain, with the wet path and with
// Calm. Only the long waves (10, 7 and 5 blocks) tilt the normal, so the edge cannot flicker.
// gauss_cdf is the Abramowitz and Stegun 7.1.26 erf. tools/uw_avg_curves.mjs checks the closed form below against the
// numeric average (largest error 0.12, edge width within 10 percent).
float uw_gauss_cdf(float x) {
  float t = 1.0 / (1.0 + 0.3275911 * abs(x) * 0.70710678);
  float y = 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-0.5 * x * x);
  return x >= 0.0 ? 0.5 + 0.5 * y : 0.5 - 0.5 * y;
}

float uw_avg_sigma(float path) {
  float w_turb = 0.03 * (1.0 - exp(-uw_extinction().g * path));
#if UW_CALM
  return 0.14 + 0.04 * rainStrength + w_turb;
#else
  return 0.10 + 0.04 * rainStrength + w_turb;
#endif
}

// Window weight (share of light that leaves the water) at cosine c to the surface normal.
float uw_window_avg(float c, float sigma) {
  float tin = uw_transmission(max(c, UW_CRIT + 0.01));
  return tin * (1.0 - uw_gauss_cdf((acos(clamp(c, 0.0, 1.0)) - 0.8483) / (1.1 * sigma)));
}

// Surface slope at the world position wxz that a view ray hits after path blocks: the three long octaves of the water wave
// field, scaled by UNDERWATER_RIPPLE. The LOD water layer is flat.
vec2 uw_slope(vec2 wxz, float path, float dir_y) {
  vec2 sl = vec2(0.0);
#ifndef LOD_PATH
  if (UW_RIPPLE_EFF > 0.0) {
    float fp = water_footprint(path, dir_y);
    sl = water_slope_range(wxz, frameTimeCounter, fp, path, 0, 3) * UW_RIPPLE_EFF;
    sl /= max(1.0, length(sl) / 0.25);
  }
#endif
  return sl;
}

// Upward surface normal at the point a view ray dir hits after path blocks.
vec3 uw_normal(vec3 dir, float path) {
  vec2 sl = uw_slope(cameraPosition.xz + dir.xz * path, path, dir.y);
  return normalize(vec3(-sl.x, 1.0, -sl.y));
}

#if UW_COMBINED
// Window 7 evaluates its wave fields at the world position times this, so its waves are that much shorter.
const float UW_COMB_WAVE_SCALE = 2.6;

// The slope of window 7 in two parts at the hit point of the view ray: the long waves (octaves 0 to 2, the same field and clamp
// as uw_slope) tilt the normal of the cone edge, the short waves (octaves 3 to 6, wavelengths 3.5 to 1.2
// blocks) only bend and shade the sky. Both come from the world position of the hit, so the pattern shrinks toward the horizon
// by perspective with no extra work. wxz is scaled by UW_COMB_WAVE_SCALE, and the pixel footprint is scaled to match.
void uw_slope_split(vec2 wxz, float path, float dir_y, out vec2 sl_long, out vec2 sl_short) {
  sl_long = vec2(0.0);
  sl_short = vec2(0.0);
#ifndef LOD_PATH
  if (UW_RIPPLE_EFF > 0.0) {
    float fp = water_footprint(path, dir_y) * UW_COMB_WAVE_SCALE;
    sl_long = water_slope_range(wxz, frameTimeCounter, fp, path, 0, 3) * UW_RIPPLE_EFF;
    sl_long /= max(1.0, length(sl_long) / 0.25);
    sl_short = water_slope_range(wxz, frameTimeCounter, fp, path, 3, 7) * UW_RIPPLE_EFF;
  }
#endif
}
#endif

// Light that the water column scatters into a ray with vertical component ry, seen from vertical depth h below the
// surface. UNDERWATER_MIRROR 0 keeps one constant color. Otherwise it fades with depth, is brighter along flat rays and
// darker toward the floor.
vec3 uw_ambient(float ry, float h) {
#if UNDERWATER_MIRROR == 0
  return uw_scatter();
#else
  float up = saturate(-ry);
  return uw_scatter() * exp(-uw_extinction().g * 1.2 * h) * mix(1.25, 0.35, up);
#endif
}

#ifdef PASS_SCREEN
#if UW_CALM
// Calm: soft compression of the luminance of the sky seen through the surface. The curve is l / sqrt(1 + (l / cap)^2): it
// keeps the order and the contrast of sky and clouds and only bends the bright end toward cap, a multiple of the scatter
// color. The cap of 1.6 and the small chroma lift keep colour (hypothesis, to be calibrated on the GPU: a 1.3 cap was rated pale).
vec3 uw_calm_cap(vec3 col) {
  float l = max(luma(col), 0.0001);
  float cap = 1.6 * 10.8 * luma(uw_scatter());
  vec3 c = col * inversesqrt(1.0 + (l / cap) * (l / cap));
  return max(mix(vec3(luma(c)), c, 1.2), vec3(0.0));
}
#endif

#if UW_CLEAR
// UNDERWATER_WINDOW 6 (clear): no window, no mirror, no rim. The surface is transparent from below. The sky pixel that the deferred
// pass drew (sky, sun and the full detail clouds, as above water) is seen straight along the view direction. The water only absorbs
// along the path to the surface (long for flat rays) and adds its veil, so the view fades into the water colour toward the horizon.
// A few pixels of ripple offset (composite) give the surface its movement.
const float UW_CLEAR_RIPPLE_PX = 14.0;
vec3 uw_clear_apply(vec3 sky, float path) {
  float p = clamp(path, 0.25, 60.0);
  vec3 trans = exp(-uw_extinction() * p);
  float veil = 1.0 - exp(-uw_extinction().g * p * 0.5);
  vec3 col = sky * trans + uw_scatter() * (0.6 * veil);
#if UW_CALM
  return uw_calm_cap(col);
#else
  return col;
#endif
}
#endif

#if UW_COMBINED
// UNDERWATER_WINDOW 7 (combined). The clear sky of window 6 stays the base. Its weight is the tilt averaged Fresnel
// transmission with a floor, so the whole sky stays visible outside the cone. What the floor removes is replaced by a sharp
// analytic mirror and a flat water body colour, which gives the cone a soft bright rim and the surface a readable
// edge. The cone angle and the edge width never depend on depth. Depth only dims the luma and adds a veil.
// tools/uw_combined_curves.mjs checks these weights (sums, floor, edge slope, in to out luma ratio).
const float UW_COMB_FLOOR_CAP = 0.88;
const float UW_COMB_FLOOR_MIN = 0.12;
// Colour grade by depth and angle: the sky seen through the cone keeps more green and red, the water around it and deeper water
// shifts to saturated teal blue. Multipliers on the linear colour.
const vec3 UW_COMB_TINT_IN = vec3(0.60, 0.90, 1.00);
const vec3 UW_COMB_TINT_OUT = vec3(0.36, 0.66, 0.86);
const float UW_COMB_HALO_POWER = 10.0;
// The sky fades into the water colour as the wet path to the surface grows, so the surface does not read as a distant sky.
const float UW_COMB_VEIL_MAX = 0.85;
const float UW_COMB_VEIL_START = 1.5;
const float UW_COMB_VEIL_DENSITY = 0.09;
const float UW_COMB_SLOPE_MAX = 0.4;
// Largest height of the wave field below (sum of slope amplitude over wave number, e = 1 at every crest).
const float UW_COMB_H_MAX = 0.207;
// Time scale of the surface terms: 0 freezes the pattern, Calm slows it to 0.6, Normal keeps the wave speed.
#if UNDERWATER_SURFACE_MOTION == 0
#define UW_COMB_TIME 0.0
#elif UNDERWATER_SURFACE_MOTION == 1
#define UW_COMB_TIME 0.6
#else
#define UW_COMB_TIME 1.0
#endif
#if UNDERWATER_SURFACE == 0
#define UW_COMB_FLOOR 0.62
#define UW_COMB_OUTDIM 0.85
#define UW_COMB_RIMGAIN 0.08
#define UW_COMB_MIRROR 0.4
#define UW_COMB_RIM 0.5
#define UW_COMB_RIPPLE_K 60.0
#define UW_COMB_RIPPLE_MAX 4.0
#define UW_COMB_CREST 0.08
#define UW_COMB_WAVE 0.15
#define UW_COMB_GLITTER 0.6
#define UW_COMB_BAND 0.5
#define UW_COMB_HALO 0.5
#elif UNDERWATER_SURFACE == 2
#define UW_COMB_FLOOR 0.34
#define UW_COMB_OUTDIM 0.55
#define UW_COMB_RIMGAIN 0.38
#define UW_COMB_MIRROR 0.8
#define UW_COMB_RIM 3.0
#define UW_COMB_RIPPLE_K 150.0
#define UW_COMB_RIPPLE_MAX 9.0
#define UW_COMB_CREST 0.18
#define UW_COMB_WAVE 0.30
#define UW_COMB_GLITTER 1.6
#define UW_COMB_BAND 1.4
#define UW_COMB_HALO 1.0
#else
#define UW_COMB_FLOOR 0.46
#define UW_COMB_OUTDIM 0.70
#define UW_COMB_RIMGAIN 0.22
#define UW_COMB_MIRROR 0.6
#define UW_COMB_RIM 2.0
#define UW_COMB_RIPPLE_K 100.0
#define UW_COMB_RIPPLE_MAX 6.0
#define UW_COMB_CREST 0.12
#define UW_COMB_WAVE 0.22
#define UW_COMB_GLITTER 1.0
#define UW_COMB_BAND 0.9
#define UW_COMB_HALO 0.75
#endif

// Wave height field of the combined view: five sharpened sine waves (crest shape exp(sin x - 1)) whose directions are spread
// around the whole circle, so the pattern has irregular cells overhead and, by perspective alone, rows near the horizon. It
// depends only on the world hit point p, the time and the pixel footprint fp (waves shorter than a pixel fade out), never on the view direction. speed
// scales the time; each wave rate is rounded by wrap_rate so the field does not jump when frameTimeCounter wraps.
// grad is the slope (height gradient) of all waves, gdisp the slope of the three shortest ones: the refraction offset uses it so that the picture never shifts as a whole.
void uw_wave_field(vec2 p, float speed, float fp, out float hgt, out vec2 grad, out vec2 gdisp) {
  hgt = 0.0;
  grad = vec2(0.0);
  gdisp = vec2(0.0);
  for (int i = 0; i < 5; i++) {
    float fi = float(i);
    float k = 0.9 * pow(1.45, fi);
    float ang = 2.399963 * (fi + 1.0) + 0.4;
    vec2 d = vec2(cos(ang), sin(ang));
    float x = dot(p, d) * k - wrap_rate(sqrt(k) * speed) * frameTimeCounter + 6.2832 * fract(0.6180339887 * (fi + 1.0));
    float e = exp(sin(x) - 1.0);
    float s = 0.075 * pow(0.93, fi) * (1.0 - smoothstep(1.26 / k, 3.14 / k, fp));
    hgt += s / k * e;
    vec2 gi = d * (s * cos(x) * e);
    grad += gi;
    if (i >= 2) {
      gdisp += gi;
    }
  }
}

// Refraction offset of the sky in pixels per unit of surface slope (at 1440 lines; UW_COMB_RIPPLE_MAX is the soft limit of the offset in pixels). It is largest at the
// surface and falls by exp(-depth / 10), so the offset has no jump when the eye reaches the water.
// Flat rays get a smaller offset (down to 0.15) because the waves shrink toward the horizon and a large offset would smear them.
float uw_comb_ripple_px(float depth, float dir_y) {
  return UW_COMB_RIPPLE_K * exp(-max(depth, 0.0) * 0.1) * clamp(dir_y * 2.5, 0.15, 1.0);
}

// 1 at the surface, 0 from 2.5 blocks of eye depth down.
float uw_comb_near(float depth) {
  return 1.0 - smoothstep(0.3, 2.5, depth);
}

// What the surface mirrors: the veil of the water column along the path eye to surface to a floor guessed eight blocks
// below the surface, brighter along flat rays, plus a dark floor term that fades with the path. ry is the downward
// component of the reflected ray.
vec3 uw_mirror_analytic(float ry, float path) {
  float s = min(8.0 / max(ry, 0.05), 120.0);
  vec3 tx = exp(-uw_extinction() * (path + s));
  vec3 sc = uw_scatter();
  return sc * mix(1.25, 0.35, ry) * (1.0 - tx.g) + 0.9 * sc * tx;
}

// sky is the deferred sky pixel, dir the view direction, nw the normal of the long waves at the hit point (it shapes the cone edge),
// wg and wh the slope and the height of the wave field there, path the eye to surface distance along the ray and depth the vertical
// eye depth below the surface. The wave terms fall by exp(-depth / 10): the surface stays readable at 6 blocks and is gone by about 12.
vec3 uw_combined_apply(vec3 sky, vec3 dir, vec3 nw, vec2 wg, float wh, float path, float depth) {
  float p = clamp(path, 0.25, 60.0);
  float h = max(depth, 0.0);
  float near = uw_comb_near(h);
  float fade = exp(-h / 10.0);
  float a = uw_window_avg(max(dot(dir, nw), 0.0), uw_avg_sigma(p));
  float fl = clamp(UW_COMB_FLOOR, UW_COMB_FLOOR_MIN, UW_COMB_FLOOR_CAP);
  float cs = exp(-h / 10.0);
  float wt = fl + (1.0 - fl) * a;
  // Shading of the wave field, a function of the hit point only: the faces that turn toward a fixed light are bright, the faces that
  // turn away are dark, and the level crest tops show thin bright lines. Bright cloud takes less shade so that it stays readable.
  vec3 sd = sun_dir_world();
  vec2 lh = normalize(sd.xz + vec2(0.28, 0.21));
  float lam = clamp(dot(wg, lh) * 9.0, -1.0, 1.0);
  float crest = smoothstep(0.5, 1.0, wh / UW_COMB_H_MAX) * exp(-sq(length(wg) * 12.0));
  float cloud = 1.0 - 0.3 * smoothstep(0.4, 1.0, luma(sky));
  float shade = 1.0 + (UW_COMB_WAVE * lam + UW_COMB_CREST * crest) * fade * cloud;
  vec3 trans = exp(-uw_extinction() * p);
  float veil = 1.0 - exp(-uw_extinction().g * p * 0.5);
  vec3 sky_t = sky * trans + uw_scatter() * (0.6 * veil);
  vec3 mir = uw_mirror_analytic(max(-reflect(dir, -nw).y, 0.05), p);
  mir *= 1.0 + 0.12 * UW_COMB_RIM * (1.0 + 0.5 * near) * 4.0 * a * (1.0 - a) * (1.0 + 0.5 * lam);
  mir *= 1.0 + 0.6 * UW_COMB_WAVE * fade * lam;
  vec3 body = uw_ambient(-0.5, h);
  vec3 col = (sky_t * wt + mir * ((1.0 - wt) * UW_COMB_MIRROR) + body * ((1.0 - wt) * (1.0 - UW_COMB_MIRROR))) * shade;
  // Sun glitter: the sky ray tilted by the wave slope points at the sun.
  vec3 d2 = normalize(dir - 2.0 * vec3(wg.x, 0.0, wg.y));
  float gl = pow(max(dot(d2, sd), 0.0), 500.0) * smoothstep(0.05, 0.3, sd.y) * (1.0 - rainStrength);
  col += vec3(1.0, 0.92, 0.78) * (gl * UW_COMB_GLITTER * fade * exp(-h / 5.0) * wt);
  // Grazing view: the surface mirrors the lit water body in a soft band at the horizon, broken up by the waves.
  float hb = 1.0 - smoothstep(0.0, 0.15, dir.y);
  col += uw_scatter() * (UW_COMB_BAND * hb * fade * (1.0 + 0.5 * lam));
  col *= mix(UW_COMB_TINT_IN, UW_COMB_TINT_OUT, clamp((1.0 - a) + (1.0 - exp(-h / 8.0)), 0.0, 1.0));
  // The cone: a narrower edge of the same window function (about 80 px wide at 1440 lines, bent by the same normal) darkens the
  // water around it and carries a soft bright ring. Both fade with depth, like the waves, so the surface is clear at 6 blocks and nearly gone by 12.
  float a2 = uw_window_avg(max(dot(dir, nw), 0.0), 0.4 * uw_avg_sigma(p));
  col *= mix(1.0, UW_COMB_OUTDIM, (1.0 - a2) * cs);
  col *= 1.0 + UW_COMB_RIMGAIN * cs * 4.0 * a2 * (1.0 - a2) * (1.0 + 0.4 * lam);
  // Soft glow around the sun, wider than the glitter: the lit water column above the swimmer.
  float halo = pow(max(dot(dir, sd), 0.0), UW_COMB_HALO_POWER) * smoothstep(0.05, 0.3, sd.y) * (1.0 - rainStrength);
  col += vec3(0.10, 0.20, 0.18) * (halo * UW_COMB_HALO * exp(-h / 8.0));
  col = col * exp(-0.055 * h) + uw_scatter() * (0.5 * (1.0 - exp(-0.15 * h)));
  col = mix(col, uw_ambient(-0.3, h), UW_COMB_VEIL_MAX * (1.0 - exp(-max(p - UW_COMB_VEIL_START, 0.0) * UW_COMB_VEIL_DENSITY)));
#if UW_CALM
  return uw_calm_cap(col);
#else
  return col;
#endif
}
#endif

#if DIMENSION == 0 && WATER_QUALITY >= 1
#define REFRACT_ACTIVE 1

// Wave slope written by the water program: 0.5 plus the slope in both channels, 0 where there is no water.
uniform sampler2D colortex11;

// Alpha of colortex11 is the hand mask: the first person arm and held items write 1.
bool water_hand_px(ivec2 q) {
  return texelFetch(colortex11, q, 0).a > 0.5;
}

// Pixel of the opaque scene that is seen through the water at px. Returns px when there is no water or when
// WATER_REFRACTION is 0. The offset is the small angle shift of a refracted ray (about a quarter of the slope times the
// path), with the slope capped at three times WATER_SLOPE_BASE, the path weight peaking at 2.5 blocks and fading for
// deeper water (the absorption hides it there), and the result limited to 0.8 percent of the screen. A sample is
// rejected when it is not seen through water, when it is the sky where px is not or the other way round, or when it
// lies in front of the water surface; the offset is then halved once and tried again before px is used.
// tint is the hue shift of the scene seen through the water at px, computed from the same path length: the water layer
// already weights the scene by the scalar transmittance (water_trans_scalar), so this is the per channel Beer-Lambert
// transmittance divided by that scalar. Red fades first, then green, and the brightness stays with the alpha blend.
// It is 1 where there is no water and while the camera is under water.
ivec2 water_refract_px(ivec2 px, out vec3 tint) {
  tint = vec3(1.0);
  vec2 pk = texelFetch(colortex11, px, 0).rg;
  if (pk.r < 0.01) {
    return px;
  }
  vec2 res = vec2(viewWidth, viewHeight);
  float d0 = texelFetch(depthtex0, px, 0).r;
  float d1 = texelFetch(depthtex1, px, 0).r;
  vec3 vp0 = view_pos_from_depth((vec2(px) + 0.5) / res, d0);
  float dist0 = length(vp0);
  float thick = d1 >= 1.0 ? 64.0 : clamp(length(view_pos_from_depth((vec2(px) + 0.5) / res, d1)) - dist0, 0.0, 64.0);
  if (isEyeInWater == 0) {
    vec3 tr = water_transmittance(thick);
    tint = mix(tr / max(water_trans_scalar(tr), 0.0001), vec3(1.0), water_lod_k(dist0));
  }
  if (WATER_REFRACTION <= 0.0) {
    return px;
  }
  vec2 sl = pk - 0.5;
  sl /= max(1.0, length(sl) / (3.0 * WATER_SLOPE_BASE));
  float depth_w = thick * exp(-0.4 * thick);
  vec3 dv = mat3(gbufferModelView) * vec3(-sl.x, 0.0, -sl.y);
  float k = 0.25 * depth_w * WATER_REFRACTION * far_fade(dist0, 60.0, 200.0) / max(-vp0.z, 0.5);
  vec2 off = clamp(dv.xy * k * vec2(gbufferProjection[0][0], gbufferProjection[1][1]) * 0.5, vec2(-0.008), vec2(0.008));
  for (int i = 0; i < 2; i++) {
    ivec2 q = clamp(px + ivec2(floor(off * res + 0.5)), ivec2(0), ivec2(res) - 1);
    float dq = texelFetch(depthtex1, q, 0).r;
    bool water_q = texelFetch(colortex11, q, 0).r >= 0.01;
    water_q = water_q && !water_hand_px(q);
    bool sky_ok = (dq >= 1.0) == (d1 >= 1.0);
    bool behind = dq >= 1.0 || length(view_pos_from_depth((vec2(q) + 0.5) / res, dq)) >= dist0 - 0.2;
    if (water_q && sky_ok && behind) {
      return q;
    }
    off *= 0.5;
  }
  return px;
}
#endif
#endif

#endif

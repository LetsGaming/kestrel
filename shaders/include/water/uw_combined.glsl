#ifndef INCLUDE_UW_COMBINED
#define INCLUDE_UW_COMBINED 1

// uw_combined_apply: the sky, the mirror and the wave shading of the surface from below (UNDERWATER_WINDOW 7), with its
// constants and wave field. Include after settings.glsl and uniforms.glsl.

#include "/include/math.glsl"
#include "/include/sky/sky.glsl"
#include "/include/water/optics.glsl"
#include "/include/water/uw_optics.glsl"

#ifdef PASS_SCREEN
#if UW_COMBINED
// UNDERWATER_WINDOW 7 (combined). The clear sky of window 6 stays the base. Its weight is the tilt averaged Fresnel
// transmission with a floor, so the whole sky stays visible outside the cone. What the floor removes is replaced by a sharp
// analytic mirror and a flat water body colour, which gives the cone a soft bright rim and the surface a readable
// edge. The cone angle and the edge width never depend on depth. Depth only dims the luma and adds a veil.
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
// Fine ripple light on the surface itself, sampled at the real hit point: it gives the eye a distance cue that the sky cannot.
const float UW_COMB_DETAIL_SCALE = 7.0;
const float UW_COMB_DETAIL_SPEED = 1.6;
const float UW_COMB_DETAIL_FADE = 10.0;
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
  float dh;
  vec2 dg, dd;
  uw_wave_field((cameraPosition.xz + dir.xz * p) * UW_COMB_DETAIL_SCALE, WATER_WAVE_SPEED * UW_COMB_TIME * UW_COMB_DETAIL_SPEED, water_footprint(p, dir.y) * UW_COMB_DETAIL_SCALE, dh, dg, dd);
  float spark = smoothstep(0.45, 0.85, dh / UW_COMB_H_MAX);
  float dfade = exp(-max(p - 1.0, 0.0) / UW_COMB_DETAIL_FADE);
  col *= 1.0 + dfade * (0.45 * spark - 0.08 + 0.15 * clamp(dot(dg, lh) * 9.0, -1.0, 1.0));
  col = mix(col, uw_ambient(-0.3, h), UW_COMB_VEIL_MAX * (1.0 - exp(-max(p - UW_COMB_VEIL_START, 0.0) * UW_COMB_VEIL_DENSITY)));
#if UW_CALM
  return uw_calm_cap(col);
#else
  return col;
#endif
}
#endif
#endif

#endif

#ifndef INCLUDE_WATER_VIEW
#define INCLUDE_WATER_VIEW 1

// What the camera sees under water and through water: the sky window above a swimmer and the refracted scene behind a
// water surface. Include after settings.glsl and uniforms.glsl.

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/sky/sky.glsl"
#include "/include/sky/fog.glsl"
#include "/include/sky/skymap.glsl"
#if UW_PHYS && !defined(LOD_PATH)
#include "/include/water_slope.glsl"
#endif
#include "/include/uw_map.glsl"

// 1 inside the cone where light leaves the water (cos of the angle to the surface normal above about 0.66), 0 where
// the surface mirrors the inside of the water.
float uw_window(float c) {
  return smoothstep(0.62, 0.72, c);
}

#if UNDERWATER_WINDOW > 0
const float UW_CRIT = 0.6612;

// Weight of the window: 0.5 at the critical angle, about one degree wide (about three with UNDERWATER_WINDOW_FILTER).
#if UNDERWATER_WINDOW_FILTER
#define UW_EDGE_HALF 0.02
#else
#define UW_EDGE_HALF 0.007
#endif
float uw_window_edge(float c) {
  return smoothstep(UW_CRIT - UW_EDGE_HALF, UW_CRIT + UW_EDGE_HALF, c);
}

// The view direction tilted by a small analytic wave slope that depends only on the direction and the time. The sky
// and the water layer both call it with the same direction, so they share one edge. It is off with UNDERWATER_DISTORT 0.
vec3 uw_wave_dir(vec3 dir) {
#if UW_DISTORT_EFF > 0
  vec2 p = dir.xz / max(dir.y, 0.35);
#ifdef LOD_PATH
  float t = 0.0;
#else
  float t = frameTimeCounter;
#endif
  vec2 sl = vec2(sin(p.x * 5.0 + p.y * 2.0 + t * wrap_rate(0.9)) + 0.6 * sin(p.y * 11.0 - t * wrap_rate(1.3)),
                 cos(p.y * 6.0 - p.x * 3.0 + t * wrap_rate(0.8)) + 0.6 * cos(p.x * 13.0 + t * wrap_rate(1.1))) * 0.018;
  vec3 n = normalize(vec3(-sl.x, 1.0, -sl.y));
  vec3 axis = vec3(-n.z, 0.0, n.x);
  return normalize(dir + cross(axis, dir));
#else
  return dir;
#endif
}
#endif

// Premultiplied color of the water surface seen from below. dir is the view direction, nw the wave normal.
vec4 uw_surface_below(vec3 dir, vec3 nw, float sky_lm) {
#if UW_SKYVIEW
  return vec4(0.0);
#endif
#if UNDERWATER_WINDOW > 0
  float tir = 0.92 * (1.0 - uw_window_edge(uw_wave_dir(dir).y));
#else
  float tir = 0.92 * (1.0 - uw_window(dot(dir, nw)));
#endif
  return vec4(uw_scatter() * mix(0.5, 1.0, sky_lm) * tir, tir);
}

#if UW_PHYS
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

#if UW_AVG
// UNDERWATER_WINDOW 4 and 5: the window edge is the Fresnel transmission averaged over the tilt of the surface, not a tuned
// smooth step. The tilt is gaussian with standard deviation sigma (radians), so the edge widens by itself with rain, with
// the wet path and with Calm. Only the long waves (10, 7 and 5 blocks) tilt the normal, so the edge cannot flicker.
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
#endif

// Surface slope at the world position wxz that a view ray hits after path blocks. Five octaves (wavelengths about 5 to
// 1.2 blocks) of the water wave field plus the rain rings, scaled by UNDERWATER_RIPPLE. The water layer and the
// composite both call it with the same hit point, so they share one edge. The LOD water layer is flat.
vec2 uw_slope(vec2 wxz, float path, float dir_y) {
  vec2 sl = vec2(0.0);
#ifndef LOD_PATH
  if (UW_RIPPLE_EFF > 0.0) {
    float fp = water_footprint(path, dir_y);
#if UW_AVG
    sl = water_slope_range(wxz, frameTimeCounter, fp, path, 0, 3) * UW_RIPPLE_EFF;
    sl /= max(1.0, length(sl) / 0.25);
#else
    sl = water_slope_range(wxz, frameTimeCounter, fp, path, 2, 7);
    sl += water_ripple_slope(wxz, path, fp);
#if UW_NAT
    sl *= UW_RIPPLE_EFF;
#else
    sl *= UW_RIPPLE_EFF * mix(0.12, 1.0, smoothstep(0.0, 0.35, abs(dir_y - UW_CRIT)));
#endif
    sl /= max(1.0, length(sl) / 0.45);
#endif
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
// The slope of window 7 in two parts at the hit point of the view ray: the long waves (octaves 0 to 2, the same field and clamp
// as uw_slope for windows 4 and up) tilt the normal of the cone edge, the short waves (octaves 3 to 6, wavelengths 3.5 to 1.2
// blocks) only bend and shade the sky. Both come from the world position of the hit, so the pattern shrinks toward the horizon
// by perspective with no extra work.
void uw_slope_split(vec2 wxz, float path, float dir_y, out vec2 sl_long, out vec2 sl_short) {
  sl_long = vec2(0.0);
  sl_short = vec2(0.0);
#ifndef LOD_PATH
  if (UW_RIPPLE_EFF > 0.0) {
    float fp = water_footprint(path, dir_y);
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

#if UNDERWATER_WINDOW_FILTER && !UW_NAT
// Bright band of the water surface seen from below around the critical angle, where the reflectance reaches 1 and the
// surface shows the lit water column at grazing incidence. cy is the view direction y (the cosine to the surface normal).
float uw_rim(float cy) {
  float off = (degrees(acos(clamp(cy, -1.0, 1.0))) - 48.4) / 3.5;
  return exp(-off * off);
}
#endif

// What the surface mirrors for a view ray dir that hits it after path blocks.
vec3 uw_mirror(vec3 dir, vec3 nw, float path) {
  return uw_ambient(reflect(dir, -nw).y, path * dir.y);
}

#if UW_NAT
#define UW_LEAK_A 0.6
#define UW_LEAK_H0 1.5

// Half width of the soft window edge in cosine space. It grows with the wave slope (s_rms), with rain and with the length
// of the wet path (scattering blurs the rim), and Calm keeps it wide. The cone is also widened by the slope, at most
// from 97 to about 109 degrees (the cosine of the critical angle shifts by at most 0.08).
float uw_edge_half(float s_rms, float path, float h) {
  float w_turb = 0.08 * (1.0 - exp(-uw_extinction().g * path));
#if UW_CALM
  return clamp(max(1.1 * s_rms + w_turb + 0.02, 0.12), 0.12, 0.15);
#else
  float w_min = mix(0.045, 0.02, smoothstep(0.5, 3.0, h));
  return clamp(1.1 * s_rms + w_turb + 0.02, w_min, 0.15);
#endif
}

// Share of the mirror that lets the sky through close to the surface: strong within about a block of the surface and
// gone in deep water, strongest near the critical angle and fading toward flat rays. h is the vertical distance from the eye
// up to the hit point (path times dir.y), hd the horizontal distance to it. The second term is a distance fade, weak
// and only for shallow depth. Closer than about two blocks to the surface the leak fades
// out (the surface is then a plain mirror below the critical angle, like with window 2), because the eye sees the sky
// through the leak along grazing rays only.
float uw_leak(float c, float h, float hd) {
  float near = exp(-h / UW_LEAK_H0);
  float far = 0.5 * (1.0 - smoothstep(4.0, 16.0, hd)) * exp(-h / (3.0 * UW_LEAK_H0));
  return UW_LEAK_A * saturate(near + far) * smoothstep(0.1, 0.55, c) * smoothstep(0.4, 2.5, h);
}
#endif

// Premultiplied color of the water surface seen from below: the mirror, weighted by the Fresnel reflectance. The
// composite shows the refracted sky behind it, so the blend is the exact Fresnel mix of window and mirror. With
// UNDERWATER_WINDOW 3 the edge at the critical angle is a smooth step of variable width instead of the sharp square root
// of the Fresnel curve, and the mirror lets the sky through near the surface.
vec4 uw_surface_below_phys(vec3 dir, float dist) {
  float d = max(dist, 0.25);
#if UW_AVG
  vec3 nw = uw_normal(dir, d);
  float c = max(dot(dir, nw), 0.0);
  float f = 1.0 - uw_window_avg(c, uw_avg_sigma(d));
#if UW_AVG_CLEAR
  float clr = (1.0 - smoothstep(0.15, 1.2, d * dir.y)) * (1.0 - smoothstep(0.0, 0.2, UW_CRIT - c));
  f *= 1.0 - 0.5 * clr;
#endif
  return vec4(uw_mirror(dir, nw, d) * f, f);
#elif UW_NAT
  vec2 sl = uw_slope(cameraPosition.xz + dir.xz * d, d, dir.y);
  vec3 nw = normalize(vec3(-sl.x, 1.0, -sl.y));
  float c = max(dot(dir, nw), 0.0);
  float s_rms = 0.6 * length(sl) + 0.1 * rainStrength;
  float w = uw_edge_half(s_rms, d, d * dir.y);
  float crit = UW_CRIT - min(0.25 * s_rms, 0.08);
  float f = 1.0 - smoothstep(crit - w, crit + w, c) * uw_transmission(max(c, UW_CRIT + 0.01));
  f *= 1.0 - uw_leak(c, d * dir.y, d * sqrt(max(1.0 - dir.y * dir.y, 0.0)));
  return vec4(uw_mirror(dir, nw, d) * f, f);
#else
  vec3 nw = uw_normal(dir, d);
  float f = 1.0 - uw_transmission(max(dot(dir, nw), 0.0));
#if UNDERWATER_WINDOW_FILTER
  vec3 m = uw_mirror(dir, nw, d) + uw_scatter() * (3.0 * uw_rim(dir.y));
  return vec4(m * f, f);
#else
  return vec4(uw_mirror(dir, nw, d) * f, f);
#endif
#endif
}
#endif

#ifdef PASS_SCREEN
// Color along dir where nothing opaque is hit while the camera is under water: the compressed sky and the sun inside
// the window, deep water color outside it.
vec3 uw_view(vec3 dir) {
  vec3 deep = uw_scatter();
  float w = uw_window(dir.y);
  if (w <= 0.0) {
    return deep;
  }
  float s_in = sqrt(max(1.0 - dir.y * dir.y, 0.0001));
  float s_out = min(s_in * 1.333, 1.0);
  vec3 rd = vec3(dir.x / s_in * s_out, sqrt(max(1.0 - s_out * s_out, 0.0)), dir.z / s_in * s_out);
  vec3 sky = sky_radiance(rd) + sun_disk(rd);
  return mix(deep, sky * exp(-uw_extinction() * 2.0), w);
}

#if UNDERWATER_WINDOW > 0
// Like uw_view with the shared wave tilt, a one degree edge, a thin bright rim at the edge that rises with the Fresnel
// reflectance, the sky map (with clouds) in the window and absorption along path, the length of the view ray from the
// eye to the water surface in blocks. The sky map is not updated while the eye is under water, so its clouds are stale
// until the camera surfaces.
vec3 uw_view_window(vec3 dir, float path) {
  vec3 deep = uw_scatter();
  vec3 dp = uw_wave_dir(dir);
  float c = dp.y;
  float w = uw_window_edge(c);
  float s_in = sqrt(max(1.0 - c * c, 0.0001));
  float s_out = min(s_in * 1.333, 1.0);
  float off = (degrees(acos(clamp(c, -1.0, 1.0))) - 48.1) / 1.5;
  vec3 rim = deep * (2.0 * exp(-off * off) * pow(s_out, 8.0));
  if (w <= 0.0) {
    return deep + rim;
  }
  vec3 rd = vec3(dp.x / s_in * s_out, sqrt(max(1.0 - s_out * s_out, 0.0)), dp.z / s_in * s_out);
  vec3 sky = sky_radiance(rd);
#ifdef SKYMAP_ACTIVE
  vec3 sm = skymap_sample(rd, 0.0);
  sky = mix(sky, sm, smoothstep(0.0005, 0.002, luma(sm)));
#endif
  sky += sun_disk(rd);
  return mix(deep, sky * exp(-uw_extinction() * path), w) + rim;
}
#endif

#if UW_PHYS
// Whole screen wobble offset of the pixel px, shared by the whole screen and the window only modes.
ivec2 uw_wobble_px(ivec2 px) {
  vec2 res = vec2(viewWidth, viewHeight);
  vec2 uv = (vec2(px) + 0.5) / res;
  float tm = frameTimeCounter;
  vec2 w = vec2(sin(uv.y * 23.0 + tm * wrap_rate(0.9)) + sin(uv.y * 9.0 - tm * wrap_rate(0.6)),
                cos(uv.x * 19.0 + tm * wrap_rate(0.8)) + cos(uv.x * 7.0 + tm * wrap_rate(0.5))) * 0.0011;
  return clamp(ivec2((uv + w) * res), ivec2(0), ivec2(res) - 1);
}

#if UW_CALM
// Calm: soft compression of the luminance of the sky seen through the window, so that the window is at most about 1.3
// times as bright as the water around it. The curve is l / sqrt(1 + (l / cap)^2): it keeps the order and the contrast of
// sky and clouds and only bends the bright end toward cap, a multiple of the scatter color (a hypothesis, to be calibrated).
#if UW_AVG
// Windows 4 and 5: a higher cap (1.6) and a small chroma lift, so Calm keeps colour and contrast (hypothesis for AC8 of the design,
// to be calibrated on the GPU: Calm was rated pale with the 1.3 cap).
vec3 uw_calm_cap(vec3 col) {
  float l = max(luma(col), 0.0001);
  float cap = 1.6 * 10.8 * luma(uw_scatter());
  vec3 c = col * inversesqrt(1.0 + (l / cap) * (l / cap));
  return max(mix(vec3(luma(c)), c, 1.2), vec3(0.0));
}
#else
vec3 uw_calm_cap(vec3 col) {
  float l = max(luma(col), 0.0001);
  float cap = 1.3 * 10.8 * luma(uw_scatter());
  return col * inversesqrt(1.0 + (l / cap) * (l / cap));
}
#endif
#endif

// Soft glare of the sun seen through the surface: two Lorentzian terms around the refracted sun direction, so it follows
// the ripples and has no ring.
vec3 uw_glare(vec3 rd) {
  vec3 s = sun_dir_world();
  float xs = max(1.0 - dot(rd, s), 0.0);
  float g = 0.5 / pow(1.0 + xs / 0.012, 1.5) + 0.06 / (1.0 + xs / 0.12);
  vec3 c = mix(vec3(1.0, 0.50, 0.20), vec3(1.0, 0.92, 0.78), smoothstep(0.0, 0.35, s.y));
  return c * g * smoothstep(-0.05, 0.05, s.y) * (1.0 - 0.9 * rainStrength);
}

// Sky map sample for the window. The window compresses the sky radially near its rim (f is the sky angle in radians that
// one pixel spans, along the elevation) and the map is a polar grid whose texels span up to 10 degrees at the zenith, so a
// plain sample shows streaks along the elevation and a fan of spokes around the zenith. The B-spline center is averaged
// with two bilinear taps along the elevation (spread by f) and two along the azimuth (spread by the local texel size).
#ifdef SKYMAP_ACTIVE
vec4 uw_map_sample(vec3 rd, float f) {
  float hl = length(rd.xz);
  vec2 h = hl > 0.0001 ? rd.xz / hl : vec2(1.0, 0.0);
  vec3 te = vec3(rd.y * h.x, -hl, rd.y * h.y);
  vec3 ta = vec3(-h.y, 0.0, h.x);
  float hs = float(textureSize(colortex12, 0).x);
  float tex = min(2.0 / (hs * 0.6 * max(hl, 0.02) * pow(max(rd.y, 0.02), -0.4)), 0.2);
  float tau = min(0.5 * tex, 0.1);
  float rad = max(min(f, 0.25) * 0.45, 0.6 * tau);
  vec4 c = skymap_bspline(rd) * 0.3;
  c += 0.2 * (skymap_bilinear4(skymap_uv(normalize(rd + te * rad))) + skymap_bilinear4(skymap_uv(normalize(rd - te * rad))));
  c += 0.15 * (skymap_bilinear4(skymap_uv(normalize(rd + ta * tau))) + skymap_bilinear4(skymap_uv(normalize(rd - ta * tau))));
#if UW_FILT
  c = c * 0.5 + 0.125 * (skymap_bilinear4(skymap_uv(normalize(rd + te * (0.5 * rad)))) + skymap_bilinear4(skymap_uv(normalize(rd - te * (0.5 * rad))))
                       + skymap_bilinear4(skymap_uv(normalize(rd + ta * (0.5 * tau)))) + skymap_bilinear4(skymap_uv(normalize(rd - ta * (0.5 * tau)))));
#endif
  return c;
}
#endif

// Sky seen through the surface along rd. The map holds sky and clouds (no sun while the camera is under water, see
// deferred_skymap.glsl); the sun, the moon and the stars are analytic and the clouds dim them.
vec3 uw_sky(vec3 rd, float f) {
#ifdef SKYMAP_ACTIVE
  vec4 m = uw_map_sample(rd, f);
  float tr = saturate((m.a - 0.55) * 2.5);
  return m.rgb + (sun_disk(rd) + uw_glare(rd)) * tr;
#else
  return sky_radiance(rd) + sun_disk(rd) + uw_glare(rd);
#endif
}

// Color behind the water surface at pixel px for a view ray dir that reaches no opaque block: the refracted sky
// through the rippled surface, brightened by n squared and absorbed along the wet path. Where the surface is missing or
// dir points down, the ambient color of the water.
vec3 uw_sky_pixel(ivec2 px, vec3 dir) {
  float d0 = texelFetch(depthtex0, px, 0).r;
  if (d0 >= 1.0 || dir.y <= 0.0) {
    return uw_ambient(dir.y, 2.0);
  }
  float path = clamp(length(view_pos_from_depth((vec2(px) + 0.5) / vec2(viewWidth, viewHeight), d0)), 0.25, 80.0);
  vec3 nw = uw_normal(dir, path);
  float cc = max(dot(dir, nw), 0.0);
#if UW_AVG
  float s_in = sqrt(max(1.0 - cc * cc, 0.0001));
  float s_out = min(s_in * UW_N, 1.0);
  vec3 rd = (dir - cc * nw) / s_in * s_out + sqrt(max(1.0 - s_out * s_out, 0.0)) * nw;
  bool tir = false;
#else
  vec3 rd = refract(dir, -nw, UW_N);
  bool tir = dot(rd, rd) < 0.5;
#endif
  if (tir) {
#if UW_NAT
    rd = normalize(dir - cc * nw) + 0.2 * smoothstep(0.0, 0.15, UW_CRIT - cc) * nw;
#elif UW_FILT
    return uw_ambient(dir.y, 2.0);
#else
    return vec3(0.0);
#endif
  }
  vec3 rn = normalize(rd);
  float pix = 2.0 / (gbufferProjection[1][1] * viewHeight);
  float f = pix * UW_N * max(dot(dir, nw), 0.0) / max(dot(rn, nw), 0.04);
#if UW_NAT
  float wa = tir ? 1.0 : 1.0 - smoothstep(0.0, 0.12, rn.y);
  vec3 sk = wa >= 1.0 ? sky_radiance(rn) : mix(uw_sky(rn, f), sky_radiance(rn), wa);
  vec3 col = sk * (UW_N * UW_N) * exp(-uw_extinction() * path);
  if (tir) {
    col = mix(col, uw_scatter(), 0.5 * smoothstep(0.0, 0.15, UW_CRIT - cc));
  }
#else
  vec3 col = uw_sky(rn, f) * (UW_N * UW_N) * exp(-uw_extinction() * path);
#endif
#if UW_CALM
  return uw_calm_cap(col);
#else
  return col;
#endif
}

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
const float UW_COMB_WAVE_SCALE = 2.6;
// Colour grade by depth and angle: the sky seen through the cone keeps more green and red, the water around it and deeper water
// shifts to saturated teal blue. Multipliers on the linear colour.
const vec3 UW_COMB_TINT_IN = vec3(0.60, 0.90, 1.00);
const vec3 UW_COMB_TINT_OUT = vec3(0.36, 0.66, 0.86);
const float UW_COMB_HALO_POWER = 10.0;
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
// depends only on the world hit point p, the time t and the pixel footprint fp (waves shorter than a pixel fade out), never on the view direction. grad is the slope (height gradient) of all waves, gdisp the slope of the three shortest ones: the refraction offset uses it so that the picture never shifts as a whole.
void uw_wave_field(vec2 p, float t, float fp, out float hgt, out vec2 grad, out vec2 gdisp) {
  hgt = 0.0;
  grad = vec2(0.0);
  gdisp = vec2(0.0);
  for (int i = 0; i < 5; i++) {
    float fi = float(i);
    float k = 0.9 * pow(1.45, fi);
    float ang = 2.399963 * (fi + 1.0) + 0.4;
    vec2 d = vec2(cos(ang), sin(ang));
    float x = dot(p, d) * k - sqrt(k) * t + 6.2832 * fract(0.6180339887 * (fi + 1.0));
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

// Same formula as the map mirror block below. The map never exists in this window.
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
#if UW_CALM
  return uw_calm_cap(col);
#else
  return col;
#endif
}
#endif

#ifdef UWMAP_ACTIVE
#include "/include/noise.glsl"

// What the mirror shows where no map data exists: the veil of the water column along the path eye to surface to a floor
// guessed eight blocks below the surface, brighter along flat rays, plus a dark floor term that fades with the path. ry
// is the downward component of the reflected ray.
vec3 uw_mirror_analytic(float ry, float path) {
  float s = min(8.0 / max(ry, 0.05), 120.0);
  vec3 tx = exp(-uw_extinction() * (path + s));
  vec3 sc = uw_scatter();
  return sc * mix(1.25, 0.35, ry) * (1.0 - tx.g) + 0.9 * sc * tx;
}

#if DEBUG_VIEW == 34
float uw_dbg_w = -1.0;
vec3 uw_dbg_m = vec3(0.0);
#endif

// Mirror color of the water surface for a view ray dw (world, pointing up) that hits it after path blocks, from the
// direction map. The reflected ray uses a calmed normal (35 percent of the ripple tilt); the full tilt only sets the blur
// radius. One fixed point step moves the lookup to the direction under which the eye sees the floor point that the
// reflected ray reaches (flat floor at the depth stored for the plain mirror direction). The color is absorbed over the
// extra water path and blended with the analytic color by the map confidence, so there is no hard switch. Where the map has
// no data at the stepped direction (it is near the horizon, which a camera that looked down never saw), the lookup moves to
// the plain reflected direction.
// It depends only on the reflected ray and the confidence, so it has no edge at the critical angle.
vec3 uw_map_mirror(ivec2 px, vec3 dw, vec3 nw, float path, float wt) {
  float h = path * dw.y;
  vec3 nc = normalize(mix(vec3(0.0, 1.0, 0.0), nw, 0.35));
  vec3 r = reflect(dw, -nc);
  float ry = max(-r.y, 0.05);
  vec3 ana = uw_mirror_analytic(ry, path);
  if (wt <= 0.0) {
    return ana;
  }
  vec2 uvr = uw_map_uv(r);
  ivec2 hs = textureSize(colortex14, 0);
#if UW_FILT
  vec2 dc0 = uw_map_dc(uvr);
  float c0 = dc0.y;
  float fb = clamp(mix(6.0, dc0.x, smoothstep(0.05, 0.4, c0)), 0.5, 64.0);
#else
  ivec2 p0 = ivec2(min(int(uvr.x * float(hs.x)), hs.x - 1), min(int(uvr.y * float(hs.y)), hs.y - 1));
  float c0 = texelFetch(colortex14, p0, 0).a;
  float fb = clamp(mix(6.0, texelFetch(colortex15, p0, 0).r, smoothstep(0.05, 0.4, c0)), 0.5, 64.0);
#endif
  float fl = h + fb;
  vec2 hz = dw.xz * path + r.xz * (fl / ry);
  vec3 dd = vec3(hz.x, -fb, hz.y);
  float len = length(dd);
  vec2 uvd = uw_map_uv(dd / len);
#if UW_FILT
  float tp = smoothstep(0.05, 0.4, uw_map_dc(uvd).y);
#else
  ivec2 pd = ivec2(min(int(uvd.x * float(hs.x)), hs.x - 1), min(int(uvd.y * float(hs.y)), hs.y - 1));
  float tp = smoothstep(0.05, 0.4, texelFetch(colortex14, pd, 0).a);
#endif
  float dux = uvd.x - uvr.x;
  vec2 uv0 = vec2(uvr.x + (dux - floor(dux + 0.5)) * tp, mix(uvr.y, uvd.y, tp));
  len = mix(fb / ry, len, tp);

  float slope = length(nw.xz) / max(nw.y, 0.2);
  float rad = clamp(0.8 * slope, 0.05, 0.2);
#if UNDERWATER_MAP_SMOOTH
  rad = max(rad, 0.16 * 4.0 * c0 * (1.0 - c0));
#endif
#if TAA_ENABLED
  float phi = 6.2831853 * blue(px, frameCounter);
  const int TAPS = 2;
  const float TAP_STEP = 3.1415927;
#else
  float phi = 6.2831853 * blue(px, 0);
  const int TAPS = 4;
  const float TAP_STEP = 1.5707963;
#endif
  float cel = cos(mix(UW_MAP_EL0, UW_MAP_EL1, uv0.y));
  float du = rad / (max(cel, 0.2) * 6.2831853);
  float dv = 0.7 * rad / (UW_MAP_EL1 - UW_MAP_EL0);
  vec4 acc = vec4(0.0);
  for (int i = 0; i < TAPS; i++) {
    float a = phi + TAP_STEP * float(i);
    acc += uw_map_bilinear(uv0 + vec2(-cos(a) * du, sin(a) * dv));
  }
  acc /= float(TAPS);
  float conf = acc.a;
  vec3 col = acc.rgb / max(acc.a, 0.0001);
#if UNDERWATER_MAP_SMOOTH
  {
    float du2 = 0.3 / (max(cel, 0.2) * 6.2831853);
    float dv2 = 0.7 * 0.3 / (UW_MAP_EL1 - UW_MAP_EL0);
    vec4 co = vec4(0.0);
    for (int i = 0; i < 3; i++) {
      float a = phi + 2.0943951 * float(i);
      co += uw_map_bilinear(uv0 + vec2(-cos(a) * du2, sin(a) * dv2));
    }
    co /= 3.0;
    vec3 ccol = co.rgb / max(co.a, 0.0001);
    col = mix(ccol, col, smoothstep(0.05, 0.5, conf));
    conf = max(conf, co.a * 0.7);
  }
#endif
  float extra = max(path + fl / ry - len, 0.0);
  vec3 sc = uw_scatter();
  col = mix(sc, water_soft_luma(col, 0.7), exp(-uw_path_extinction() * extra));
  float w = smoothstep(0.02, 0.8, conf) * smoothstep(0.0, 0.04, uv0.y);
  vec3 res = mix(ana, col, w);
#if DEBUG_VIEW == 34
  uw_dbg_w = w;
  uw_dbg_m = res;
#endif
  return mix(ana, res, wt);
}
#endif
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

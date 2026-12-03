#ifndef INCLUDE_CLOUDS_THIN
#define INCLUDE_CLOUDS_THIN 1

// The cirrus and altocumulus layers, and cloud_layer, which composes them behind the main layer.

#include "/include/math.glsl"
#include "/include/sky/sky.glsl"
#include "/include/sky/fog.glsl"
#include "/include/sky/cloud_wind.glsl"
#include "/include/sky/clouds/config.glsl"
#include "/include/sky/clouds/weather.glsl"
#include "/include/sky/clouds/density.glsl"
#include "/include/sky/clouds/light.glsl"
#include "/include/sky/clouds/march.glsl"

// Weather state of the thin layers: x is the altocumulus amount, y the cirrus amount (0 to 1). CLOUDS_AMOUNT sets clear
// (1: little alto, much cirrus), fair (2) or overcast (3: a closed alto sheet, cirrus mostly hidden). Two slow waves
// (periods of 1800 s and 720 s, both divide the 3600 s wrap of frameTimeCounter) vary the mix over time. Rain removes both;
// the main deck is the rain and overcast cloud. The cumulus coverage itself stays in cloud_weather, so shadows are unchanged.
vec2 cloud_thin_mix() {
  float t = frameTimeCounter;
  float mood = 0.5 + 0.3 * sin(t * 0.0034907 + 0.7) + 0.2 * sin(t * 0.0087266 + 2.9);
  float alto = CLOUDS_AMOUNT == 1 ? 0.2 : (CLOUDS_AMOUNT == 2 ? 0.45 : 0.4);
  float cir = CLOUDS_AMOUNT == 1 ? 0.35 : (CLOUDS_AMOUNT == 2 ? 0.06 : 0.0);
  alto *= mix(0.45, 1.25, mood);
  cir *= mix(1.2, 0.6, mood);
  return clamp(vec2(alto, cir) * (1.0 - cloud_state().rain_k), 0.0, 1.0);
}

// Time scale of the drift of the thin layers.
const float CLOUD_ALTO_WIND = 1.25;
const float CLOUD_CIRRUS_WIND = 1.6;

#ifdef CLOUD_TRACK_DIST
float cloud_cirrus_dist = 0.0;
float cloud_alto_dist = 0.0;
// Opacity weighted distance of the last cloud_layer (0: no cloud) and its wind speed as a multiple of CLOUD_WIND_VEC.
float cloud_layer_dist = 0.0;
float cloud_layer_wind = 1.0;

// wm, wa and wc are the shares of the pixel that the volume, the alto sheet and the cirrus cover.
void cloud_layer_track(float wm, float wa, float wc) {
  float dm = cloud_main_dist_w > 0.0 ? cloud_main_dist_sum / cloud_main_dist_w : 0.0;
  wm = cloud_main_dist_w > 0.0 ? wm : 0.0;
  float w = wm + wa + wc;
  if (w <= 0.0001) {
    cloud_layer_dist = 0.0;
    cloud_layer_wind = 1.0;
    return;
  }
  cloud_layer_dist = (wm * dm + wa * cloud_alto_dist + wc * cloud_cirrus_dist) / w;
  cloud_layer_wind = (wm + wa * CLOUD_ALTO_WIND + wc * CLOUD_CIRRUS_WIND) / w;
}
#endif

// High cirrus: one plane, a curl warp (finite difference of a value noise) bends the coordinates, then one fibre density
// stretched along the wind. Premultiplied like cloud_main.
vec4 cloud_cirrus_t(vec3 dir, vec3 sky, float time) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float ay = dir.y;
  float amt = cloud_thin_mix().y;
  if (ay < 0.08 || amt < 0.02) {
    return none;
  }
  float h = cloud_base_y() + CLOUD_CIRRUS_Y - cameraPosition.y;
  if (h <= 0.0) {
    return none;
  }
  float t = h / ay;
#ifdef CLOUD_TRACK_DIST
  cloud_cirrus_dist = t;
#endif
  vec2 q = CLOUD_R15 * (cameraPosition.xz + dir.xz * t + cloud_wind(time * CLOUD_CIRRUS_WIND));
  vec2 c0 = q * (1.0 / 1300.0) + vec2(1.7, 9.2);
  float n0 = cloud_vnoise2(c0);
  vec2 curl = vec2(cloud_vnoise2(c0 + vec2(0.0, 0.1)) - n0, n0 - cloud_vnoise2(c0 + vec2(0.1, 0.0))) * 10.0;
  q += curl * 520.0;
  float fx = q.x / 2800.0;
  float fy = q.y / 520.0;
  float n = 0.6 * cloud_vnoise2(vec2(fx + 1.3, fy)) + 0.4 * cloud_vnoise2(vec2(fx * 2.7 + 3.7, fy * 2.3));
  float thr = 0.74 - 0.14 * amt;
  if (n <= thr) {
    return none;
  }
  float cov = smoothstep(0.55, 0.78, cloud_vnoise2(q * (1.0 / 4200.0) + vec2(6.3, 2.1)));
  float a = smoothstep(thr, thr + 0.2, n) * cov * 0.16 * smoothstep(0.08, 0.2, ay);
  if (a < 0.004) {
    return none;
  }
  vec3 ld;
  vec3 sun_c;
  float dw = cloud_light(ld, sun_c);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y);
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb = mix(vec3(luma(sky_up)), sky_up, 0.85) * 0.9 + 0.004;
  float ph = 0.5 + 0.3 * min(fog_hg(dot(dir, ld), 0.4), 5.0);
  vec3 rgb = amb + sun_c * (sun_vis * ph * 0.55);
  rgb = cloud_finish(rgb, min(t, 2500.0), dir, sky, dw, 0.0);
  return vec4(rgb * a, 1.0 - a);
}

// Altocumulus sheet: one plane above the main deck, small lobes from one tap of the shape texture (150 and 300 block cells)
// cut by a patchy coverage, so the sheet has gaps. Thick lobes shade themselves, thin edges glow. Tiers 1 and 2 only.
vec4 cloud_alto_t(vec3 dir, vec3 sky, float time) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float ay = dir.y;
  float amt = cloud_thin_mix().x;
  if (ay < 0.06 || amt < 0.03) {
    return none;
  }
  float h = cloud_base_y() + CLOUD_ALTO_Y - cameraPosition.y;
  if (h <= 0.0) {
    return none;
  }
  float t = h / ay;
#ifdef CLOUD_TRACK_DIST
  cloud_alto_dist = t;
#endif
  vec2 q = CLOUD_R15 * (cameraPosition.xz + dir.xz * t + cloud_wind(time * CLOUD_ALTO_WIND));
  vec4 sh = textureLod(cloud_shape3d, vec3(q.x * 2.0, time * (1200.0 / 3600.0), q.y * 2.0) / CLOUD_SHAPE_PERIOD, 0.0);
  float pc = 0.6 * cloud_vnoise2(q * (1.0 / 2600.0) + vec2(4.1, 7.7)) + 0.4 * cloud_vnoise2(q * (1.0 / 950.0) + vec2(1.3, 2.9));
  float fine = textureLod(cloud_shape3d, vec3(q.x * 7.0, time * (1200.0 / 3600.0) + 37.0, q.y * 7.0) / CLOUD_SHAPE_PERIOD, 0.0).a;
  float x = mix(sh.a, sh.b, 0.3) + 0.45 * (fine - 0.55) + 1.1 * (pc - (0.8 - 0.33 * amt));
  float dd = smoothstep(0.50, 0.86, x);
  float a = dd * 0.55 * smoothstep(0.06, 0.18, ay) * (1.0 - smoothstep(2800.0, 4200.0, t));
  if (a < 0.004) {
    return none;
  }
  vec3 ld;
  vec3 sun_c;
  float dw = cloud_light(ld, sun_c);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y);
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb = mix(vec3(luma(sky_up)), sky_up, 0.9) * CLOUD_P_COOL * mix(0.85, 0.65, dd) + 0.004;
  float ph = 0.45 + 0.3 * min(fog_hg(dot(dir, ld), 0.5), 6.0);
  vec3 rgb = amb + sun_c * (sun_vis * ph * mix(0.55, 0.4, dd));
  rgb = cloud_finish(rgb, min(t, 3000.0), dir, sky, dw, 0.0);
  return vec4(rgb * a, 1.0 - a);
}

// The thin layers fade between the old and the new time base at the frameTimeCounter wrap, like the main layer.
vec4 cloud_cirrus(vec3 dir, vec3 sky) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, frameTimeCounter);
  if (k >= 1.0) {
    return cloud_cirrus_t(dir, sky, frameTimeCounter);
  }
  vec4 acc = vec4(0.0);
  for (int i = 0; i < 2; i++) {
    acc += wrap_weight(k, i) * cloud_cirrus_t(dir, sky, wrap_time(frameTimeCounter, i));
  }
  return acc;
}

vec4 cloud_alto(vec3 dir, vec3 sky) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, frameTimeCounter);
  if (k >= 1.0) {
    return cloud_alto_t(dir, sky, frameTimeCounter);
  }
  vec4 acc = vec4(0.0);
  for (int i = 0; i < 2; i++) {
    acc += wrap_weight(k, i) * cloud_alto_t(dir, sky, wrap_time(frameTimeCounter, i));
  }
  return acc;
}

// Returns premultiplied cloud color in rgb and the transmittance in a (1 means no cloud): the volume in front of the
// wisps.
vec4 cloud_layer(vec3 dir, vec3 sky) {
#ifdef CLOUD_TRACK_DIST
  cloud_main_dist_sum = 0.0;
  cloud_main_dist_w = 0.0;
#endif
  vec4 c = cloud_main(dir, sky);
  if (c.a < 0.02) {
#ifdef CLOUD_TRACK_DIST
    cloud_layer_track(1.0 - c.a, 0.0, 0.0);
#endif
    return c;
  }
  vec4 w = cloud_cirrus(dir, sky);
#if CLOUD_QUALITY > 0
  vec4 a = cloud_alto(dir, sky);
#ifdef CLOUD_TRACK_DIST
  cloud_layer_track(1.0 - c.a, c.a * (1.0 - a.a), c.a * a.a * (1.0 - w.a));
#endif
  w = vec4(a.rgb + a.a * w.rgb, a.a * w.a);
#endif
  return vec4(c.rgb + c.a * w.rgb, c.a * w.a);
}

#endif

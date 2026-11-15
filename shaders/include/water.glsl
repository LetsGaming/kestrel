#ifndef INCLUDE_WATER
#define INCLUDE_WATER 1

#include "/include/lighting/surface.glsl"
#include "/include/sky/clouds.glsl"
#include "/include/sky/skymap.glsl"
#ifndef LOD_PATH
#include "/include/lighting/ripples.glsl"
#endif

#ifndef LOD_PATH
// Wave octaves: all twelve (wavelengths 10 to 0.21 blocks) at REFLECTIONS 2, the eight longest (down to 0.87 blocks) below
// it. The gain restores the slope the four dropped octaves carried (equal amplitude, random phase: sqrt(12 / 8)).
#if REFLECTIONS >= 2
#define WATER_OCTAVES 12
#define WATER_OCTAVE_GAIN 1.0
#else
#define WATER_OCTAVES 8
#define WATER_OCTAVE_GAIN 1.22
#endif

// Surface slope at world position wp: WATER_OCTAVES (12 or 8) sharpened sine waves (wavelengths 10 to 0.21 blocks, each 1.42 times shorter)
// with a slow domain warp. The directions form a narrow fan around one flow direction (like a river, wider in rain) and
// every octave is modulated along its own crest line, so the crests are short elongated ridges and not endless lines.
// The whole pattern also drifts downstream. The crest shape exp(sin x - 1) is narrow with flat troughs; its slope is cos x
// times the same exp, scaled so one wave peaks at its slope amplitude. An octave fades out with the pixel footprint fp
// (blocks) between 0.2 and 0.5 of its wavelength (no aliasing), and with the distance between 2.5 and 9 wavelengths plus
// 15 and 20 blocks, so the long waves carry the calm far surface and the short ones only show close up. Both fades fall
// with the wavelength, so the octaves are sorted and the loop stops at the first one that is gone.
// Rain lifts the short waves. Typical slope is about 0.1 at WATER_WAVE_STRENGTH 1.0 (WATER_SLOPE_BASE, shared with the
// refraction).
// Temporal frequency is 1.2 sqrt(k) / (1 + 0.15 k): the long waves keep a calm swell (a 10 block wave takes 7 s per
// period) and the short ripples, which only ride on the long waves, move at most about half as fast as before. The same
// factor slows the downstream drift of each octave. Short waves at the old sqrt(k) speed read as nervous next to a river.
vec2 water_slope(vec2 wp, float t, float fp, float dist) {
  const vec2 flow = vec2(0.94, 0.34);
  vec2 p0 = wp + 1.3 * vec2(sin(wp.y * 0.19 + t * 0.11), sin(wp.x * 0.16 - t * 0.09 + 1.7));
  float gust = 0.8 + 0.2 * sin(dot(wp, vec2(0.061, 0.047)) + t * 0.07);
  float rk = 1.0 + 1.3 * rainStrength;
  float spread = 0.5 + 0.5 * rainStrength;
  vec2 s = vec2(0.0);
  float k = 0.62;
  float sa = WATER_SLOPE_BASE * 0.8;
  for (int i = 0; i < WATER_OCTAVES; i++) {
    float wl = 6.2832 / k;
    float fade = (1.0 - smoothstep(1.26 / k, 3.14 / k, fp)) * far_fade(dist, 2.5 * wl + 15.0, 9.0 * wl + 20.0);
    if (fade <= 0.001) {
      break;
    }
    float fi = float(i + 1);
    float ha = fract(0.6180339887 * fi);
    float hb = fract(0.7548776662 * fi + 0.31);
    float ang = 0.35 + spread * sin(fi * 2.399963 + 0.7) + (hb - 0.5) * 0.3 + 0.1 * sin(t * 0.05 + 6.2832 * ha);
    vec2 dir = vec2(cos(ang), sin(ang));
    float sf = 1.0 / (1.0 + 0.15 * k);
    vec2 p = p0 - flow * (0.3 * sf * t);
    float x = dot(p, dir) * k - 1.2 * sqrt(k) * sf * t + 6.2832 * ha;
    float along = dot(p, vec2(-dir.y, dir.x)) * (k * 0.2) + 6.2832 * hb - 0.35 * t * sqrt(k) * sf;
    float ridge = 0.55 + 0.45 * sin(along);
    float amp = sa * fade * ridge * (i == 0 ? gust : (i >= 3 ? rk : 1.0)) * (i >= 6 ? gust : 1.0);
    s += dir * (amp * 1.87 * cos(x) * exp(sin(x) - 1.0));
    k *= 1.42;
    sa *= 0.97;
  }
  s *= WATER_WAVE_STRENGTH * WATER_OCTAVE_GAIN * (1.0 + 0.6 * rainStrength);
  return s / max(1.0, length(s) / 0.7);
}

// Wave strength factor from the view: waves fade to flat with the distance and, down to 45 percent, at grazing
// angles, where the sharp crests would only sparkle.
float water_wave_fade(float dist, float dir_y) {
  return water_far_k(dist) * mix(0.45, 1.0, smoothstep(0.03, 0.25, abs(dir_y)));
}

// Rain rings on open water within about 30 blocks of the camera, from wet_ripples. Costs nothing when it is dry.
vec2 water_ripple_slope(vec2 wp, float dist, float fp) {
  float k = rainStrength * far_fade(dist, 14.0, 30.0) * (1.0 - smoothstep(0.1, 0.35, fp));
  if (k <= 0.02) {
    return vec2(0.0);
  }
  return wet_ripples(wp, frameTimeCounter, rainStrength).xy * k;
}
#endif

// The sky direction map (skymap.glsl) carries sky and clouds for every reflected direction, so the cloud plane stays only
// for the paths without it: REFLECTIONS 0 and the LOD water.
#ifdef SKYMAP_ACTIVE
#define WATER_SKY_SSR 1
#endif

#if defined(CLOUDS_ACTIVE) && !defined(WATER_SKY_SSR)
// Plane approximation of the clouds, hit from the water surface at world position wpos. lc is light_color().
vec3 water_clouds(vec3 rd, vec3 sky, vec3 wpos, vec3 lc) {
  float h = cloud_base_y() - wpos.y;
  if (rd.y < 0.06 || h <= 0.0) {
    return sky;
  }
  vec2 hit = wpos.xz + rd.xz * (h / rd.y);
  float a = cloud_reflect_alpha(hit) * smoothstep(0.06, 0.2, rd.y) * 0.9;
  vec3 c = mix(vec3(luma(sky)), sky, 0.7) * mix(0.74, 0.92, rainStrength) + 0.006 + lc * (0.4 * (1.0 - rainStrength));
  return mix(sky, water_soft_luma(c, 1.5), a);
}
#endif

float water_schlick(float c) {
  float p = 1.0 - c;
  float p2 = p * p;
  return 0.02 + 0.98 * p2 * p2 * p;
}

#if WATER_FOAM && !defined(LOD_PATH)
// Thin white edge where the water is shallow (vertical depth to the opaque pixel behind it below about 0.3 blocks),
// broken up by two slow sines and lapping in and out. Fades out between 28 and 80 blocks. thick is the path length
// behind the surface; 64 means nothing was found behind it. Only on top faces and not at grazing views: there the
// vertical depth behind the surface is small everywhere (a tank wall, any far shore), which painted a white band.
float water_foam(vec3 rel, float thick, float dir_y, float top) {
  float vd = thick * abs(dir_y);
  float dist = length(rel);
  if (top < 0.9 || thick >= 63.0 || vd > 0.6 || dist > 80.0) {
    return 0.0;
  }
  vec2 wp = rel.xz + cameraPosition.xz;
  float t = frameTimeCounter;
  float nz = 0.5 + 0.25 * sin(wp.x * 2.9 + wp.y * 1.7 + t * 0.6) + 0.25 * sin(wp.y * 4.3 - wp.x * 2.1 - t * 0.8);
  float lap = 0.5 + 0.5 * sin(t * 1.1 + (wp.x + wp.y) * 0.35);
  float fw = mix(0.08, 0.3, lap) * (0.55 + 0.9 * nz);
  float steep = smoothstep(0.12, 0.35, abs(dir_y));
  return (1.0 - smoothstep(fw * 0.35, fw, vd)) * steep * far_fade(dist, 28.0, 80.0) * (1.0 - 0.5 * rainStrength);
}
#endif

// Shades a water pixel. n is the (possibly wave perturbed) world normal, n_geo the flat one used for diffuse light,
// rel the camera relative position, dir the normalized view direction, thick the water path length in blocks
// behind the surface, tint the vertex color (biome water color), shore the 0 to 1 edge fade.
// rough_floor keeps the glint broad where the waves have faded out. sky_w returns the weight of the sky reflection in
// the premultiplied result (Fresnel times sky occlusion), which the screen space reflection pass swaps for the scene.
// Returns the straight (not premultiplied) color.
vec3 water_shade(vec3 n, vec3 n_geo, vec3 rel, vec3 dir, float thick, float shore, vec3 tint, vec2 lm, int flags,
                 float rough_floor, out float alpha, out float sky_w) {
  float ndv = max(dot(n, -dir), 0.02);
  // Fresnel from a cosine half way to the flat normal: at grazing angles the wave normal would make it flicker.
  float ndv_f = mix(max(dot(n_geo, -dir), 0.02), ndv, 0.5);
  float fres = max(water_schlick(ndv_f), 0.02 + 0.12 * rainStrength) * shore;

  vec3 trans = water_transmittance(thick);
  float a_abs = 1.0 - water_trans_scalar(trans);
  float vdepth = thick * max(abs(dir.y), 0.15);
  float deep = 1.0 - exp(-vdepth * water_extinction().g * 1.2);
  vec3 biome = srgb_to_linear(tint);
  biome /= max(max(biome.r, max(biome.g, biome.b)), 0.001);
  vec3 hue = mix(vec3(1.0), clamp(biome / vec3(0.065, 0.23, 1.0), 0.25, 4.0), 0.35);
  vec3 scatter = mix(vec3(0.03, 0.18, 0.24), vec3(0.01, 0.06, 0.16), deep) * hue;
  if (rainStrength > 0.001) {
    vec3 zen = sky_radiance(vec3(0.0, 1.0, 0.0));
    scatter = mix(scatter, zen * vec3(0.92, 1.0, 1.1) * (luma(scatter) * 0.8 / max(luma(zen), 0.001)), 0.65 * rainStrength);
  }

  float sun_vis;
#if REFLECTIONS >= 2
  vec3 diff = light_surface_vis(scatter, n_geo, lm, 1.0, flags, rel, sun_vis);
#else
  // No shadow map lookup and no cloud shadow for the water body: it is dim and soft, and the glint below takes the real
  // shadow only where it can be seen.
  // The sky light fallback is the only roof test here, so it is tightened: one leaf layer (light 14) keeps 0.76, light 12
  // keeps 0.41. The shadow map no longer darkens the water body, and this dims roofed and enclosed water instead.
  float roof = lm.y * lm.y;
  vec3 diff = light_surface_vis(scatter, n_geo, vec2(lm.x, roof * roof), 1.0, flags | GB_FLAG_NO_SHADOW, rel, sun_vis);
#endif
  float a_body = (0.08 + 0.92 * a_abs) * shore;

  float rough = water_rough(n, rough_floor);
  vec3 rd = water_reflect_dir(dir, n);
#ifdef WATER_SKY_SSR
  vec3 sky = skymap_sample(rd, rough);
  // The LOD water has no direction map: toward the LOD range the reflection drops the clouds so both look the same.
  float lod_k = water_lod_k(length(rel));
  if (lod_k > 0.001) {
    sky = mix(sky, sky_radiance(rd), lod_k);
  }
#else
  vec3 sky = sky_radiance(rd);
#endif
  vec3 lc = light_color();
#if defined(CLOUDS_ACTIVE) && !defined(WATER_SKY_SSR)
  sky = water_clouds(rd, sky, rel + cameraPosition, lc);
#endif
  float sky_occ = mix(0.04, 1.0, pow(lm.y, 6.0));

  vec3 l = light_direction();
  vec3 h = safe_normalize(l - dir, n);
  float a2 = rough * rough;
  float nh = max(dot(n, h), 0.0);
  float dd = nh * nh * (a2 - 1.0) + 1.0;
  float ggx = a2 / (3.14159265 * dd * dd);
  float fh = water_schlick(max(dot(-dir, h), 0.0));
  float spec = water_soft_cap(ggx * fh / (4.0 * max(ndv, 0.1)), 3.0);
  float gate = smoothstep(0.0, 0.06, l.y) * (1.0 - 0.8 * rainStrength) * smoothstep(0.75, 0.97, lm.y) * step(0.0, dot(n_geo, l));
  float glint_k = spec * gate * shore;
#if REFLECTIONS < 2 && !defined(LOD_PATH)
  if (glint_k > 0.004) {
    sun_vis = shadow_visibility(rel, n_geo, l, lm.y, flags);
    if (sun_vis > 0.02 && rainStrength < 1.0 && sun_dir_world().y > 0.1) {
      sun_vis *= cloud_ground_shadow(rel);
    }
  }
#endif
  vec3 glint = lc * (glint_k * sun_vis);

  alpha = fres + (1.0 - fres) * a_body;
  sky_w = fres * sky_occ;
  vec3 rgb = fres * sky * sky_occ + glint + (1.0 - fres) * diff * a_body;
#if WATER_FOAM && !defined(LOD_PATH)
  float foam = water_foam(rel, thick, dir.y, n_geo.y);
  if (foam > 0.002) {
    float fa = foam * 0.85;
    vec3 fc = vec3(0.86, 0.9, 0.92) * min(diff / max(scatter, vec3(0.001)), vec3(1.3));
    rgb = fc * fa + rgb * (1.0 - fa);
    alpha = fa + alpha * (1.0 - fa);
    sky_w *= 1.0 - fa;
  }
#endif
  return rgb / max(alpha, 0.0001);
}

#endif

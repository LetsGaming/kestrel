#ifndef INCLUDE_WATER
#define INCLUDE_WATER 1

#include "/include/lighting/surface.glsl"
#include "/include/sky/clouds.glsl"
#include "/include/sky/skymap.glsl"
#ifndef LOD_PATH
#include "/include/lighting/ripples.glsl"
#endif

#ifndef LOD_PATH
// Size of one pixel on the water in blocks, from the distance and the world view direction y.
float water_footprint(float dist, float dir_y) {
  return dist * (1.6 / viewHeight) / max(abs(dir_y), 0.06);
}

// 0 while the waves are resolved, 1 once a pixel spans most of a mid wave. Feeds the glint roughness floor.
float water_detail_loss(float fp) {
  return smoothstep(0.7, 2.0, fp);
}

// Surface slope at world position wp: ten sharpened sine waves (wavelengths 10 to 0.43 blocks, each 1.42 times shorter),
// a slow domain warp and per octave directions spread around the cloud wind (angle from a fixed spread plus a golden
// ratio jitter and a slow drift). The crest shape exp(sin x - 1) is narrow with flat troughs; its slope is cos x times the
// same exp, scaled so one wave peaks at its slope amplitude. fp is the pixel footprint in blocks: an octave fades out
// between 0.2 and 0.5 of its wavelength, and since the octaves are sorted the loop stops at the first one that is gone.
// Rain lifts the short waves. Typical slope is about 0.11 at WATER_WAVE_STRENGTH 1.0.
vec2 water_slope(vec2 wp, float t, float fp) {
  vec2 p = wp + 1.3 * vec2(sin(wp.y * 0.19 + t * 0.11), sin(wp.x * 0.16 - t * 0.09 + 1.7));
  float gust = 0.8 + 0.2 * sin(dot(wp, vec2(0.061, 0.047)) + t * 0.07);
  float rk = 1.0 + 1.3 * rainStrength;
  vec2 s = vec2(0.0);
  float k = 0.62;
  float sa = 0.11;
  for (int i = 0; i < 10; i++) {
    float fade = 1.0 - smoothstep(1.26 / k, 3.14 / k, fp);
    if (fade <= 0.001) {
      break;
    }
    float fi = float(i + 1);
    float ha = fract(0.6180339887 * fi);
    float hb = fract(0.7548776662 * fi + 0.31);
    float ang = 0.35 + 1.15 * sin(fi * 2.399963 + 0.7) + (hb - 0.5) * 0.5 + 0.12 * sin(t * 0.05 + 6.2832 * ha);
    vec2 dir = vec2(cos(ang), sin(ang));
    float x = dot(p, dir) * k - 1.03 * sqrt(k) * t + 6.2832 * ha;
    float amp = sa * fade * (i == 0 ? gust : (i >= 3 ? rk : 1.0));
    s += dir * (amp * 1.87 * cos(x) * exp(sin(x) - 1.0));
    k *= 1.42;
    sa *= 0.96;
  }
  s *= WATER_WAVE_STRENGTH * (1.0 + 0.6 * rainStrength);
  return s / max(1.0, length(s) / 0.7);
}

// Wave strength factor from the view: waves fade to flat beyond 80 to 260 blocks and, down to 45 percent, at grazing
// angles, where the sharp crests would only sparkle.
float water_wave_fade(float dist, float dir_y) {
  return far_fade(dist, 80.0, 260.0) * mix(0.45, 1.0, smoothstep(0.03, 0.25, abs(dir_y)));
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

// Identity up to half of m, then an exponential shoulder that approaches m without a hard edge.
float water_soft_cap(float x, float m) {
  float knee = 0.5 * m;
  return min(x, knee) + knee * (1.0 - exp(-max(x - knee, 0.0) / knee));
}

vec3 water_soft_luma(vec3 c, float m) {
  float l = max(luma(c), 0.0001);
  return c * (water_soft_cap(l, m) / l);
}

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

float water_rough(vec3 n, float rough_floor) {
  return clamp(0.06 + 1.2 * length(n.xz) / max(n.y, 0.2) + 0.26 * rainStrength, rough_floor, 0.5);
}

#if WATER_FOAM && !defined(LOD_PATH)
// Thin white edge where the water is shallow (vertical depth to the opaque pixel behind it below about 0.3 blocks),
// broken up by two slow sines and lapping in and out. Fades out between 28 and 80 blocks. thick is the path length
// behind the surface; 64 means nothing was found behind it.
float water_foam(vec3 rel, float thick, float dir_y) {
  float vd = thick * abs(dir_y);
  float dist = length(rel);
  if (thick >= 63.0 || vd > 0.6 || dist > 80.0) {
    return 0.0;
  }
  vec2 wp = rel.xz + cameraPosition.xz;
  float t = frameTimeCounter;
  float nz = 0.5 + 0.25 * sin(wp.x * 2.9 + wp.y * 1.7 + t * 0.6) + 0.25 * sin(wp.y * 4.3 - wp.x * 2.1 - t * 0.8);
  float lap = 0.5 + 0.5 * sin(t * 1.1 + (wp.x + wp.y) * 0.35);
  float fw = mix(0.08, 0.3, lap) * (0.55 + 0.9 * nz);
  return (1.0 - smoothstep(fw * 0.35, fw, vd)) * far_fade(dist, 28.0, 80.0) * (1.0 - 0.5 * rainStrength);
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
  float fres = max(water_schlick(ndv), 0.02 + 0.12 * rainStrength) * shore;

  vec3 ext = vec3(0.60, 0.16, 0.10) * WATER_CLARITY;
  vec3 trans = exp(-ext * thick);
  float a_abs = 1.0 - dot(trans, vec3(0.2, 0.45, 0.35));
  float vdepth = thick * max(abs(dir.y), 0.15);
  float deep = 1.0 - exp(-vdepth * 0.11 * WATER_CLARITY);
  vec3 biome = srgb_to_linear(tint);
  biome /= max(max(biome.r, max(biome.g, biome.b)), 0.001);
  vec3 hue = mix(vec3(1.0), clamp(biome / vec3(0.065, 0.23, 1.0), 0.25, 4.0), 0.35);
  vec3 scatter = mix(vec3(0.03, 0.18, 0.24), vec3(0.01, 0.06, 0.16), deep) * hue;
  vec3 zen = sky_radiance(vec3(0.0, 1.0, 0.0));
  scatter = mix(scatter, zen * vec3(0.92, 1.0, 1.1) * (luma(scatter) * 0.8 / max(luma(zen), 0.001)), 0.65 * rainStrength);

  float sun_vis;
  vec3 diff = light_surface_vis(scatter, n_geo, lm, 1.0, flags, rel, sun_vis);
  float a_body = (0.45 + 0.55 * a_abs) * shore;

  float rough = water_rough(n, rough_floor);
  vec3 rd = reflect(dir, n);
  rd.y = abs(rd.y);
#ifdef WATER_SKY_SSR
  vec3 sky = skymap_sample(rd, rough);
#else
  vec3 sky = sky_radiance(rd);
#endif
  vec3 lc = light_color();
#if defined(CLOUDS_ACTIVE) && !defined(WATER_SKY_SSR)
  sky = water_clouds(rd, sky, rel + cameraPosition, lc);
#endif
  float sky_occ = mix(0.06, 1.0, lm.y * lm.y);

  vec3 l = light_direction();
  vec3 h = safe_normalize(l - dir, n);
  float a2 = rough * rough;
  float nh = max(dot(n, h), 0.0);
  float dd = nh * nh * (a2 - 1.0) + 1.0;
  float ggx = a2 / (3.14159265 * dd * dd);
  float fh = water_schlick(max(dot(-dir, h), 0.0));
  float spec = water_soft_cap(ggx * fh / (4.0 * max(ndv, 0.1)), 6.0);
  float gate = smoothstep(0.0, 0.06, l.y) * (1.0 - 0.8 * rainStrength) * smoothstep(0.5, 0.95, lm.y) * step(0.0, dot(n_geo, l));
  vec3 glint = lc * (spec * sun_vis * gate * shore);

  alpha = fres + (1.0 - fres) * a_body;
  sky_w = fres * sky_occ;
  vec3 rgb = fres * sky * sky_occ + glint + (1.0 - fres) * diff * a_body;
#if WATER_FOAM && !defined(LOD_PATH)
  float foam = water_foam(rel, thick, dir.y);
  if (foam > 0.002) {
    float fa = foam * 0.85;
    vec3 fc = vec3(0.86, 0.9, 0.92) * (diff / max(scatter, vec3(0.001)));
    rgb = fc * fa + rgb * (1.0 - fa);
    alpha = fa + alpha * (1.0 - fa);
    sky_w *= 1.0 - fa;
  }
#endif
  return rgb / max(alpha, 0.0001);
}

#endif

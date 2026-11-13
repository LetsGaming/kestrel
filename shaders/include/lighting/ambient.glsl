#ifndef INCLUDE_AMBIENT
#define INCLUDE_AMBIENT 1

#include "/include/sky/sky.glsl"
#include "/include/lighting/night.glsl"

float sun_weight() {
#if DIMENSION == 0
  return smoothstep(-0.02, 0.15, sun_dir_world().y);
#else
  return 1.0;
#endif
}

float moon_weight() {
#if DIMENSION == 0
  return (1.0 - sun_weight()) * smoothstep(-0.02, 0.15, -sun_dir_world().y);
#else
  return 0.0;
#endif
}

vec3 light_direction() {
  vec3 s = sun_dir_world();
  return normalize(s * sun_weight() - s * moon_weight() + vec3(0.0, 0.001, 0.0));
}

vec3 light_color() {
#if DIMENSION == 0
  float h = sun_dir_world().y;
  vec3 sun_c = mix(SUN_GOLDEN_COLOR, vec3(1.0, 0.91, 0.76), smoothstep(0.0, 0.4, h));
  float sun_i = 2.5 * mix(0.45, 1.0, smoothstep(0.0, 0.35, h)) * sun_weight();
  float dim = 1.0 - 0.85 * rainStrength;
  return sun_c * (sun_i * LIGHT_SUN_INTENSITY * dim) + night_moon_light() * (moon_weight() * dim);
#elif DIMENSION == 1
  return vec3(0.45, 0.30, 0.65) * (0.8 * LIGHT_SUN_INTENSITY);
#else
  return vec3(0.0);
#endif
}

// Top faces get the full sky, bottoms and sides less, so a cube reads as lit from above.
float face_shade(vec3 n) {
  float ny2 = n.y * n.y;
  return mix(ny2 * 0.45, ny2, step(0.0, n.y)) + 0.82 * n.z * n.z + 0.70 * n.x * n.x;
}

// LIGHT_CONTRAST 1 and 2: hemispheric faces. The top keeps the full sky, sides get 0.6 and lose more of it where the
// sky is hidden, bottoms get a quarter of the downward share.
float face_shade_hemi(vec3 n, float sky_vis) {
  float up = max(n.y, 0.0);
  float down = max(-n.y, 0.0);
  float ny2 = n.y * n.y;
  float side = 0.6 * max(1.0 - ny2, 0.0) * mix(0.65, 1.0, sky_vis);
  return up * up + 0.25 * down * down * sky_vis + side;
}

// Sky light for a surface. Shade is a cool, desaturated version of the sky (about 66 percent of the way to a
// half strength sky hue), gated by a sky light curve that keeps canopy shade readable but fades out in caves.
vec3 sky_ambient(vec3 n, float sky_lm) {
#if DIMENSION == 0
  float s = pow(max(sky_lm, 0.0001), 0.6) * smoothstep(0.0, 0.2, sky_lm);
#else
  float s = 1.0;
#endif
  vec3 top = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 hor = sky_radiance(vec3(0.0, 0.0, 1.0));
  float up = n.y * 0.5 + 0.5;
  vec3 sky_c = mix(hor * 0.55, top * 0.6 + hor * 0.4, up);
#if DIMENSION == 0
  float sl = max(luma(sky_c), 0.0001);
  vec3 half_hue = mix(vec3(1.0), sky_c / sl, 0.5) * sl;
  vec3 shade_c = mix(sky_c, half_hue, 0.66);
  // Faces turned away from the sky pick up a little more sky blue, so shade is cool instead of only darker.
  float cool = (1.0 - up) * day_factor() * (1.0 - rainStrength);
  shade_c *= mix(vec3(1.0), vec3(0.96, 0.99, 1.06), cool);
  float scale = 1.35;
#else
  vec3 shade_c = sky_c;
  float scale = 2.2;
#endif
#if DIMENSION == 0 && LIGHT_CONTRAST > 0
  float fshade = face_shade_hemi(n, saturate(sky_lm));
#else
  float fshade = face_shade(n);
#endif
  vec3 amb = shade_c * (scale * LIGHT_AMBIENT_INTENSITY * s * fshade);
#if DIMENSION == 0
  float bounce = 0.06 * day_factor() * (1.0 - 0.8 * rainStrength) * (1.0 - 0.6 * up);
  amb += vec3(0.40, 0.46, 0.55) * (bounce * s * LIGHT_AMBIENT_INTENSITY);
  float shade_min = 0.05 * day_factor() * (1.0 - 0.6 * rainStrength) * s;
  amb += vec3(0.78, 0.92, 1.12) * (shade_min * LIGHT_AMBIENT_INTENSITY);
#if LIGHT_CONTRAST > 0
  // Flat share of the ambient. Direct light keeps its strength, so the sun to shade ratio on an upward face rises.
  // Rain and night keep the old level: overcast light has no contrast to restore.
#if LIGHT_CONTRAST == 2
  float flat_k = 0.38;
#else
  float flat_k = 0.54;
#endif
  amb *= mix(1.0, flat_k, day_factor() * (1.0 - 0.7 * rainStrength));
#endif
#endif
  amb = night_ambient(amb, sky_lm);
  return max(amb, vec3(0.004, 0.005, 0.007));
}

#endif

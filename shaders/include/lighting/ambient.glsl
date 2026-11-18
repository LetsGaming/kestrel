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
#if LOWSUN_FILL > 0
  float lk = lowsun_k();
  sun_i *= 1.0 + LOWSUN_SUN_GAIN * lk;
  sun_c *= mix(vec3(1.0), vec3(1.05, 0.96, 0.82), LOWSUN_WARM * lk);
#endif
  float dim = 1.0 - 0.85 * rainStrength;
  return sun_c * (sun_i * LIGHT_SUN_INTENSITY * dim) + night_moon_light() * (moon_weight() * dim);
#elif DIMENSION == 1
#if END_KEY_LIGHT == 2
  return vec3(0.55, 0.36, 0.90) * (0.60 * LIGHT_SUN_INTENSITY);
#elif END_KEY_LIGHT
  return vec3(0.60, 0.38, 0.95) * (0.85 * LIGHT_SUN_INTENSITY);
#else
  return vec3(0.45, 0.30, 0.65) * (0.8 * LIGHT_SUN_INTENSITY);
#endif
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
#if SHADOW_BOUNCE == 0
  float bounce = 0.06 * day_factor() * (1.0 - 0.8 * rainStrength) * (1.0 - 0.6 * up);
  amb += vec3(0.40, 0.46, 0.55) * (bounce * s * LIGHT_AMBIENT_INTENSITY);
#endif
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
#if LOWSUN_FILL > 0
  amb *= mix(vec3(1.0), (1.0 + LOWSUN_AMB_GAIN) * vec3(1.06, 0.98, 0.84), lowsun_k());
#endif
#endif
  amb = night_ambient(amb, sky_lm);
  return max(amb, vec3(0.004, 0.005, 0.007));
}

#if DIMENSION == -1 && NETHER_AMBIENT >= 1
// Retints finished ambient by luma only, so face_shade and the hemisphere term inside sky_ambient are not counted twice.
// Surfaces near block light (lava, glowstone) take a warm tone, far surfaces a darker cool one. Faces turned down lean warm.
vec3 nether_two_tone(vec3 amb, float block_lm, float ny) {
  float near_k = smoothstep(0.1, 0.8, block_lm);
  vec3 warm = vec3(1.0, 0.42, 0.16);
  vec3 cool = vec3(0.60, 0.80, 1.10);
  warm /= luma(warm);
  cool /= luma(cool);
  float warm_k = saturate(near_k + 0.25 * max(-ny, 0.0));
  vec3 tone = mix(cool, warm, warm_k);
  float l = luma(amb);
  vec3 tinted = tone * (l * mix(0.7, 1.0, near_k));
  return mix(amb, tinted, 0.6);
}
#endif

#if DIMENSION == -1 && NETHER_AMBIENT == 2
// Two tone ambient plus lava bounce. Down and side faces near block light take a warm bounce (squared, so only real
// undersides get much). Toward y 100 the lit ambient loses blue and green faster than red; far ceilings (no block
// light) stay cool. wy is the world height of the surface.
vec3 nether_ambient_v2(vec3 amb, float block_lm, vec3 n, float wy) {
  float near_k = smoothstep(0.1, 0.8, block_lm);
  float q = max(-n.y, 0.0) + 0.5 * sqrt(max(1.0 - n.y * n.y, 0.0));
  float under = q * q;
  float hf = saturate((wy - 32.0) / 68.0);
  vec3 lit_amb = nether_two_tone(amb, block_lm, n.y) * mix(vec3(1.0), vec3(1.0, 0.82, 0.62), hf * near_k);
  return lit_amb + vec3(1.0, 0.36, 0.10) * (0.05 * under * near_k);
}
#endif

#if DIMENSION == -1 && NETHER_DARK_FLOOR
// Lowest allowed lit color: a cool tint pulled halfway toward the biome fog hue, at a linear luma of 0.0022.
vec3 nether_floor_color() {
  vec3 f = sky_radiance(vec3(0.0, 0.0, 1.0));
  vec3 cool = vec3(0.60, 0.80, 1.10);
  vec3 tint = mix(cool / luma(cool), f / max(luma(f), 0.0001), 0.5);
  return tint * 0.0022;
}
#endif

#if DIMENSION == 1 && END_KEY_LIGHT == 2
// Luma neutral hemisphere tint: cool teal on up faces, dark violet on down faces. Brightness stays with face_shade in sky_ambient.
vec3 end_hemi_tint(float ny) {
  vec3 up_c = vec3(0.80, 0.95, 1.12);
  vec3 dn_c = vec3(1.12, 0.84, 1.10);
  return mix(dn_c / luma(dn_c), up_c / luma(up_c), ny * 0.5 + 0.5);
}
#endif

#endif

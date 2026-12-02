#ifndef INCLUDE_WATER_SURFACE
#define INCLUDE_WATER_SURFACE 1

// Shading of the water layer seen from above: body colour, far water model, foam, reflection and glint (water_shade).
// Include after settings.glsl and uniforms.glsl.

#include "/include/lighting/surface.glsl"
#include "/include/sky/clouds.glsl"
#include "/include/sky/skymap.glsl"
#ifndef LOD_PATH
#include "/include/water/slope.glsl"
#endif

#if WATER_FAR_TEXTURE
// Value noise with its analytic gradient: x is the value, yz the derivative per cell. The cell index wraps at 512 so the
// hash keeps its precision far from the origin.
float water_hash(vec2 i) {
  vec3 p3 = fract(vec3(mod(i, 512.0).xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

vec3 water_vnoise_d(vec2 p) {
  vec2 i = floor(p);
  vec2 f = p - i;
  vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  vec2 du = 30.0 * f * f * (f - 1.0) * (f - 1.0);
  float a = water_hash(i);
  float b = water_hash(i + vec2(1.0, 0.0));
  float c = water_hash(i + vec2(0.0, 1.0));
  float d = water_hash(i + vec2(1.0, 1.0));
  float k = a - b - c + d;
  return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y,
              du.x * ((b - a) + k * u.y),
              du.y * ((c - a) + k * u.x));
}

const mat2 WATER_STATIC_ROT = mat2(0.7986, -0.6018, 0.6018, 0.7986);

// Fixed (not animated) swell of the far water: two octaves of value noise, wavelengths 28 and 11 blocks, the second turned
// 37 degrees. It depends on the world position only, so the near pass and the Voxy pass show the same pattern. An octave
// fades out with the pixel footprint fp (blocks) between 0.2 and 0.5 of its wavelength. lost returns the slope energy that
// faded, which the caller adds to the glint roughness.
vec2 water_static_slope(vec2 wp, float fp, out float lost) {
  const float wl0 = 28.0;
  const float wl1 = 11.0;
  const float a0 = 0.05;
  const float a1 = 0.035;
  float w0 = 1.0 - smoothstep(0.17, 0.33, fp / wl0);
  float w1 = 1.0 - smoothstep(0.17, 0.33, fp / wl1);
  lost = length(vec2((1.0 - w0) * a0, (1.0 - w1) * a1));
  vec2 s = vec2(0.0);
  if (w0 > 0.001) {
    s += water_vnoise_d(wp / wl0).yz * (a0 * 1.7 * w0);
  }
  if (w1 > 0.001) {
    vec2 g = water_vnoise_d(WATER_STATIC_ROT * wp / wl1 + 17.3).yz;
    s += (g * WATER_STATIC_ROT) * (a1 * 1.7 * w1);
  }
  return s;
}

// Weight of the fixed swell: 0 up to 40 blocks, 1 from 110 (the animated waves fade out over the same range), lower at
// grazing angles where the slope would only sparkle.
float water_static_fade(float dist, float dir_y) {
  return (1.0 - water_far_k(dist)) * mix(0.35, 1.0, smoothstep(0.03, 0.25, abs(dir_y)));
}

// Weight of the swell on the Voxy water. The loaded chunk water has no swell, so the Voxy swell fades in from 260 to 700
// blocks and no step shows where the Voxy water begins (the chunk range is not known in the Voxy pass).
float water_lod_swell_in(float dist) {
  return smoothstep(260.0, 700.0, dist);
}

// Share of the swell tilt that stays at a distance: the swell tilt moves the sun glint lobe across the pixels, so beyond 110
// blocks only half of it stays at 220. Both water passes use it, so the handover matches.
float water_swell_keep(float dist) {
  return mix(1.0, 0.5, smoothstep(110.0, 220.0, dist));
}

// Water body depth of the far model. A slow noise varies it so the body of the water reads as patches of deeper and
// shallower water.
float water_lod_thick(vec3 dir, vec2 wp) {
  return clamp(10.0 / max(-dir.y, 0.15), 2.0, 48.0) * mix(0.65, 1.35, water_vnoise_d(wp / 110.0).x);
}

// Far water is less saturated than the body color of the near water; k is water_lod_k. water_shade already weakens the
// biome hue boost with the same k, so this only trims the remaining chroma.
vec3 water_far_grade(vec3 c, float k) {
  return mix(c, mix(vec3(luma(c)), c, 0.8), k);
}
#else
float water_lod_thick(vec3 dir, vec2 wp) {
  return clamp(10.0 / max(-dir.y, 0.15), 2.0, 48.0);
}

vec3 water_far_grade(vec3 c, float k) {
  return c;
}
#endif

float water_edge_k = 0.0;

float water_lod_k_eff(float dist) {
  return max(water_lod_k(dist), water_edge_k);
}

#ifndef LOD_PATH
// Wave strength factor from the view: waves fade to flat with the distance and, down to 45 percent, at grazing
// angles, where the sharp crests would only sparkle.
float water_wave_fade(float dist, float dir_y) {
  return water_far_k(dist) * mix(0.45, 1.0, smoothstep(0.03, 0.25, abs(dir_y)));
}

#endif

// The sky direction map (skymap.glsl) carries sky and clouds for every reflected direction, so the cloud plane stays only
// for the chunk water without it (REFLECTIONS 0).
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

#if WATER_QUALITY == 0
// Water Detail Simple, one model for chunk and LOD water so no border shows: the lit texture under a sky mirror.
vec3 water_simple(vec3 lit, vec3 n, vec3 dir, float sky_light, inout float alpha) {
  float fres = water_schlick(saturate(dot(n, -dir)));
  vec3 refl = sky_radiance(reflect(dir, n)) * (0.15 + 0.85 * sky_light);
  alpha = mix(alpha, 1.0, fres);
  return mix(lit, refl, fres);
}
#endif

#if WATER_FOAM && !defined(LOD_PATH)
// Thin white edge where the water is shallow (vertical depth to the opaque pixel behind it below about 0.3 blocks),
// broken up by two slow sines and lapping in and out. Fades out between 28 and 80 blocks. thick is the path length
// behind the surface; 64 means nothing was found behind it. Only on top faces and not at grazing views: there the
// vertical depth behind the surface is small everywhere (a tank wall, any far shore), which would paint a white band.
float water_foam(vec3 rel, float thick, float dir_y, float top) {
  float vd = thick * abs(dir_y);
  float dist = length(rel);
  if (top < 0.9 || thick >= 63.0 || vd > 0.6 || dist > 80.0) {
    return 0.0;
  }
  vec2 wp = rel.xz + cameraPosition.xz;
  float t = frameTimeCounter;
  float nz = 0.5 + 0.25 * sin(wp.x * 2.9 + wp.y * 1.7 + t * wrap_rate(0.6)) + 0.25 * sin(wp.y * 4.3 - wp.x * 2.1 - t * wrap_rate(0.8));
  float lap = 0.5 + 0.5 * sin(t * wrap_rate(1.1) + (wp.x + wp.y) * 0.35);
  float fw = mix(0.08, 0.3, lap) * (0.55 + 0.9 * nz);
  float steep = smoothstep(0.12, 0.35, abs(dir_y));
  return (1.0 - smoothstep(fw * 0.35, fw, vd)) * steep * far_fade(dist, 28.0, 80.0) * (1.0 - 0.5 * rainStrength);
}
#endif

// A biome water colour (linear, largest channel 1) equal to this leaves the scatter hue unchanged.
#define WATER_REF_BIOME vec3(0.065, 0.23, 1.0)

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
  float deep = 1.0 - exp(-vdepth * water_surface_extinction().g * 1.2);
  vec3 biome = srgb_to_linear(tint);
  biome /= max(max(biome.r, max(biome.g, biome.b)), 0.001);
#if WATER_FAR_TEXTURE
  float hue_far = water_lod_k_eff(length(rel));
  vec3 hue = mix(vec3(1.0), clamp(biome / WATER_REF_BIOME, mix(0.25, 0.5, hue_far), mix(4.0, 2.0, hue_far)),
                 0.35 * (1.0 - 0.8 * hue_far));
#else
  vec3 hue = mix(vec3(1.0), clamp(biome / WATER_REF_BIOME, 0.25, 4.0), 0.35);
#endif
  vec3 scatter = mix(vec3(0.03, 0.18, 0.24), vec3(0.01, 0.06, 0.16), deep) * hue;
  // Body chroma of the near water; the LOD water takes water_far_grade instead.
  scatter = mix(scatter, vec3(luma(scatter)), WATER_SAT_NEAR * (1.0 - water_lod_k(length(rel))));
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
  // The sky light fallback is the only roof test here, so it is steep: one leaf layer (light 14) keeps 0.76, light 12
  // keeps 0.41. It dims roofed and enclosed water.
  float roof = lm.y * lm.y;
  vec3 diff = light_surface_vis(scatter, n_geo, vec2(lm.x, roof * roof), 1.0, flags | GB_FLAG_NO_SHADOW, rel, sun_vis);
#endif
  float a_body = (0.08 + 0.92 * a_abs) * shore;

  float rough = water_rough(n, rough_floor);
  vec3 rd = water_reflect_dir(dir, n);
#ifdef WATER_SKY_SSR
  // The LOD water has no direction map: toward the LOD range the reflection drops the clouds so both look the same.
  // At weight 1 the sky map value is discarded, so it is not fetched.
  float lod_k = water_lod_k_eff(length(rel));
  vec3 sky = lod_k < 1.0 ? skymap_sample(rd, rough) : vec3(0.0);
  if (lod_k > 0.001) {
#if WATER_FAR_TEXTURE
    sky = mix(sky, fog_sky(sky_radiance(rd), rd), lod_k);
#else
    sky = mix(sky, sky_radiance(rd), lod_k);
#endif
  }
#else
  vec3 sky = sky_radiance(rd);
#if defined(LOD_PATH) && WATER_FAR_TEXTURE && DIMENSION == 0 && REFLECTIONS > 0
  sky = fog_sky(sky, rd);
#endif
#endif
  vec3 lc = light_color();
#if defined(CLOUDS_ACTIVE) && !defined(WATER_SKY_SSR)
  // The LOD water has no clouds in its reflection, so the plane fades out before the chunks end.
  sky = mix(water_clouds(rd, sky, rel + cameraPosition, lc), sky, water_lod_k_eff(length(rel)));
#endif
  float sky_occ = mix(0.04, 1.0, pow(lm.y, 6.0));

  vec3 l = light_direction();
  vec3 h = safe_normalize(l - dir, n);
  float a2 = rough * rough;
  float nh = max(dot(n, h), 0.0);
  float dd = nh * nh * (a2 - 1.0) + 1.0;
  float ggx = a2 / (3.14159265 * dd * dd);
  float fh = water_schlick(max(dot(-dir, h), 0.0));
  // The cap falls toward a low sun, so the glint column on smooth water does not clip to flat white.
  float spec = water_soft_cap(ggx * fh / (4.0 * max(ndv, 0.1)), mix(0.9, 3.0, smoothstep(0.08, 0.5, l.y)));
#if WATER_FAR_TEXTURE
  float rel_len = length(rel);
  if (rel_len > 80.0) {
    // Level around the pixel: the glint of the flat surface with a slightly wider lobe. A single pixel stays within 1.5 of
    // it, so a tilted facet cannot flash. Applies only from 80 to 140 blocks, where the swell fades in.
    float r_ref = min(max(rough_floor, LOD_WATER_ROUGHNESS) + 0.04, 0.5);
    float a2_ref = r_ref * r_ref;
    float nh_ref = max(dot(n_geo, h), 0.0);
    float dd_ref = nh_ref * nh_ref * (a2_ref - 1.0) + 1.0;
    float ndv_ref = max(dot(n_geo, -dir), 0.1);
    float spec_ref = water_soft_cap(a2_ref / (3.14159265 * dd_ref * dd_ref) * fh / (4.0 * ndv_ref), 3.0);
    float cap_k = smoothstep(80.0, 140.0, rel_len);
    spec = mix(spec, water_soft_cap(spec, 1.5 * spec_ref + 0.01), cap_k);
  }
#endif
  float gate = smoothstep(0.0, 0.06, l.y) * (1.0 - 0.8 * rainStrength) * smoothstep(0.75, 0.97, lm.y) * step(0.0, dot(n_geo, l));
  float glint_k = spec * gate * shore;
#if REFLECTIONS < 2 && !defined(LOD_PATH)
  if (glint_k > 0.004) {
    sun_vis = shadow_visibility(rel, n_geo, l, lm.y, flags);
    if (sun_vis > 0.02 && rainStrength < 1.0 && sun_dir_world().y > CS_SUN_A) {
      sun_vis *= mix(cloud_ground_shadow(rel), 1.0, water_lod_k_eff(length(rel)));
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

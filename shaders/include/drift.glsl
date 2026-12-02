#ifndef INCLUDE_DRIFT
#define INCLUDE_DRIFT 1

// Drifting snow and sand: thin broken streamers tinted into the surface colour. The pattern is fixed to the world and
// travels with the clouds (against CLOUD_WIND_DIR). The camera biome gates it, because a pixel cannot know its own biome.
#include "/include/noise.glsl"
#include "/include/sky/cloud_wind.glsl"
#include "/include/block_ids.glsl"


uniform float driftSand;
uniform float driftSnow;
uniform float frameTimeCounter;

float drift_noise(vec2 p) {
  ivec2 i = ivec2(floor(p));
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + ivec2(1, 0)), f.x), mix(hash12(i + ivec2(0, 1)), hash12(i + ivec2(1, 1)), f.x), f.y);
}

// Thin lines along the wind: the ridges of two noise layers that are stretched along it.
float drift_lines(float along, float a, float t) {
  float r1 = 1.0 - abs(2.0 * drift_noise(vec2((along - 4.0 * t) * 0.09, a * 1.2)) - 1.0);
  float r2 = 1.0 - abs(2.0 * drift_noise(vec2((along - 3.0 * t) * 0.15, a * 2.3 + 31.0)) - 1.0);
  return saturate(smoothstep(0.64, 1.0, r1) + 0.7 * smoothstep(0.64, 1.0, r2));
}

// x is the streamer coverage 0 to 1, y the strength of the faint shaded edge beside it (only when shaded is true).
// footprint is the pixel size across the wind in blocks: lines thinner than the pixel fade out, so they cannot shimmer.
vec2 drift_streamers(vec2 xz, float t, float footprint, bool shaded) {
  float aa = 1.0 - smoothstep(0.1, 0.35, footprint);
  if (aa <= 0.0) {
    return vec2(0.0);
  }
  float along = -dot(xz, CLOUD_WIND_DIR);
  float across = dot(xz, vec2(-CLOUD_WIND_DIR.y, CLOUD_WIND_DIR.x));
  // Gust patches that move downwind: most of the ground is calm most of the time.
  float gust = smoothstep(0.4, 0.7, drift_noise(vec2((along - 5.0 * t) / 22.0, across / 14.0)));
  if (gust <= 0.0) {
    return vec2(0.0);
  }
  float bend = (drift_noise(vec2((along - 2.0 * t) * 0.16, across * 0.2)) - 0.5) * 3.0 +
               (drift_noise(vec2((along - 3.5 * t) * 0.55, across * 0.6 + 7.0)) - 0.5) * 0.8;
  float a = across + bend;
  float body = drift_lines(along, a, t);
  // Breaks the lines into short wisps of uneven length.
  float wisp = smoothstep(0.38, 0.66, drift_noise(vec2((along - 4.0 * t) * 0.42, a * 1.1 + 13.0))) * 1.25;
  float grain = drift_noise(vec2((along - 7.0 * t) * 2.2, a * 8.0));
  float k = gust * wisp * aa;
  float cover = saturate(body * k * (0.05 + 1.9 * grain));
  float shade = shaded ? saturate((drift_lines(along, a - 0.16, t) - body) * k) : 0.0;
  return vec2(cover, shade);
}

// The pattern moves with frameTimeCounter, which wraps at 3600 s and would move it by an hour of wind at once. For
// DRIFT_WRAP_FADE seconds after the wrap the old and the new time base are blended, like the clouds and the water waves do.
const float DRIFT_WRAP_FADE = 6.0;
vec2 drift_streamers_wrapped(vec2 xz, float t, float footprint, bool shaded) {
  float k = smoothstep(0.0, DRIFT_WRAP_FADE, t);
  if (k >= 1.0) {
    return drift_streamers(xz, t, footprint, shaded);
  }
  vec2 acc = vec2(0.0);
  for (int i = 0; i < 2; i++) {
    acc += wrap_weight(k, i) * drift_streamers(xz, wrap_time(t, i), footprint, shaded);
  }
  return acc;
}

// Tints the sRGB encoded albedo of an upward, sky open sand or snow face.
vec3 drift_apply(vec3 albedo, int id, vec3 world, vec3 n_world, float sky_light) {
  bool sand = id == BLOCK_ID_DRIFT_SAND;
  bool snow = id == BLOCK_ID_DRIFT_SNOW;
  float biome = sand ? driftSand : (snow ? driftSnow : 0.0);
  float k = biome * smoothstep(0.85, 0.95, n_world.y) * smoothstep(0.88, 0.99, sky_light);
  if (k <= 0.001) {
    return albedo;
  }
  vec2 across = vec2(-CLOUD_WIND_DIR.y, CLOUD_WIND_DIR.x);
  float footprint = 0.5 * (abs(dot(dFdx(world.xz), across)) + abs(dot(dFdy(world.xz), across)));
  float storm = max(rainStrength, thunderStrength);
  float strength = (DRIFT_SAND_SNOW >= 2 ? 0.8 : 0.6) * (0.75 + 0.25 * storm) * k;
  // The pattern is sampled once per texel of a 16 pixel block face, so it matches the blocky surface.
  vec2 texel = (floor(world.xz * 16.0) + 0.5) / 16.0;
  vec2 s = drift_streamers_wrapped(texel, frameTimeCounter, footprint, snow) * strength;
  vec3 dust = sand ? min(albedo * vec3(1.16, 1.13, 1.08) + 0.07, vec3(1.0)) : vec3(1.0);
  return mix(albedo, dust, saturate(s.x)) * (1.0 - vec3(0.12, 0.09, 0.04) * s.y);
}

#endif

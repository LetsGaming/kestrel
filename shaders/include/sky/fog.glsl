#ifndef INCLUDE_FOG
#define INCLUDE_FOG 1

#include "/include/sky/sky.glsl"
#include "/include/math.glsl"

// The one water absorption model (Beer-Lambert): extinction per block and channel, red dies first. Used by the water
// surface shading, the scene seen through the water (composite_blend) and the fog and sky seen from below.
vec3 water_extinction() {
  return vec3(0.30, 0.09, 0.05) * WATER_CLARITY;
}

// Camera under water only. The surface seen from above keeps water_extinction().
#if UNDERWATER_VIS == 1
#define UW_EXT_SCALE 0.5
#define UW_EXT_FIXED 0.5
#define UW_NIGHT_FLOOR 0.22
#define UW_NIGHT_SPAN 0.78
#elif UNDERWATER_VIS == 2
#define UW_EXT_SCALE 0.33
#define UW_EXT_FIXED 0.0
#define UW_NIGHT_FLOOR 0.30
#define UW_NIGHT_SPAN 0.70
#else
#define UW_EXT_SCALE 1.0
#define UW_EXT_FIXED 2.0
#define UW_NIGHT_FLOOR 0.15
#define UW_NIGHT_SPAN 0.85
#endif

vec3 uw_extinction() {
#if UNDERWATER_VIS == 0
  return water_extinction();
#else
  return water_extinction() * UW_EXT_SCALE;
#endif
}

vec3 water_transmittance(float path) {
  return exp(-water_extinction() * path);
}

// Single channel stand in for a transmittance, the weight the alpha blend of the water layer applies to the scene.
float water_trans_scalar(vec3 t) {
  return dot(t, vec3(0.2, 0.45, 0.35));
}

// Typical wave slope of the lowest octave at WATER_WAVE_STRENGTH 1. The wave octaves start from it and the refraction
// offset caps the slope at three times it, so normals and refraction share one amplitude.
#define WATER_SLOPE_BASE 0.11

// Blue-green light that water scatters into the view.

vec3 uw_scatter() {
  return vec3(0.015, 0.085, 0.115) * (UW_NIGHT_FLOOR + UW_NIGHT_SPAN * day_factor());
}

vec3 fog_color_at(vec3 dir) {
  return sky_radiance(normalize(vec3(dir.x, clamp(dir.y, 0.0, 0.12) + 0.01, dir.z)));
}

// Integral of a density that is 1 below start_y and falls off exponentially above it, along a ray of length d.
float fog_airmass(float y0, float dy, float d, float start_y, float h) {
  float a = max(y0 - start_y, 0.0) / h;
  float k = dy / h;
  float dfloor = d;
  if (dy < 0.0) {
    dfloor = a > 0.0 ? min(d, a * h / -dy) : 0.0;
  }
  float x = k * dfloor;
  float ex = abs(x) < 0.001 ? dfloor : (1.0 - exp(-x)) / k;
  return exp(-a) * ex + (d - dfloor);
}

float fog_hg(float c, float g) {
  return (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * c, 1.5);
}

#if DIMENSION == 0
// Transmittance of the overworld haze over a path of length dist along dir, and the sky colored in-scatter that
// replaces the lost light. Terrain and sky pixels both come through here.
vec3 fog_scatter(float dist, vec3 dir, vec3 fc, out vec3 lin) {
  float s = float(HAZE_START);
  float d = s > 0.5 ? dist - s * (1.0 - exp(-dist / max(s, 1.0))) : dist;
  float wet = 1.0 + rainStrength * 6.0;
  float haze = FOG_DENSITY * wet;
  float y0 = cameraPosition.y;
  float airR = fog_airmass(y0, dir.y, d, 62.0, 150.0);
  float airM = fog_airmass(y0, dir.y, d, 62.0, 40.0);
  vec3 od = haze * (0.00025 * vec3(0.31, 0.67, 1.0) * airR + 0.0002 * airM);
  vec3 t = exp(-od);
  vec3 sd = sun_dir_world();
  float c = max(dot(dir, sd), 0.0);
  float phase = 0.7 * fog_hg(c, mix(0.55, 0.35, rainStrength)) + 0.3 * fog_hg(c, -0.2);
  float sun_w = min(phase * 0.08, 0.35) * smoothstep(-0.02, 0.2, sd.y) * (1.0 - rainStrength);
  lin = (fc * 0.9 + vec3(1.0, 0.78, 0.5) * sun_w) * (1.0 - t);
  return t;
}

// Sky pixels take the same haze over a fixed path of LOD_RANGE_HINT, so the lowest degrees of sky brighten toward
// the color the far terrain fades into. HORIZON_FOG 0 leaves the sky untouched.
vec3 fog_sky_air(vec3 sky, vec3 dir) {
  float w = saturate(HORIZON_FOG / 0.75);
  if (w <= 0.0) {
    return sky;
  }
  vec3 lin;
  vec3 t = fog_scatter(float(LOD_RANGE_HINT), dir, fog_color_at(dir), lin);
  return mix(sky, sky * t + lin, w);
}

vec3 fog_sky(vec3 sky, vec3 dir) {
  return isEyeInWater == 1 ? sky : fog_sky_air(sky, dir);
}
#endif

// pos is the camera relative world position, dir the normalized view direction in world space.
// Overworld: Rayleigh and Mie extinction multiply the terrain color (it keeps its hue), the lost light is replaced by
// sky colored in-scatter, and the last part of the far terrain range melts into the sky so the world has no hard end.
// Vanilla and LOD pixels use the same call.
vec3 fog_apply(vec3 color, vec3 pos, vec3 dir) {
  float dist = length(pos);
  vec3 fc = fog_color_at(dir);
#if DIMENSION == 0
  if (isEyeInWater != 1) {
    vec3 lin;
    vec3 t = fog_scatter(dist, dir, fc, lin);
    vec3 keep = color * t + lin;
    float tm = (t.r + t.g + t.b) * 0.3333;
    vec3 wash = mix(color, fc, 1.0 - tm);
    vec3 res = mix(wash, keep, HAZE_KEEP_COLOR);
    float edge_w = 0.15 * HORIZON_FOG;
    if (edge_w > 0.0) {
      float e = smoothstep(1.0 - edge_w, 1.0, dist / float(LOD_RANGE_HINT));
      res = mix(res, fc, e * e);
    }
    return res;
  }
#endif
  float k = FOG_DENSITY * 0.0004 * (1.0 + rainStrength * 7.0);
#if DIMENSION == -1
  k *= 4.0;
#endif
  if (isEyeInWater == 1) {
    vec3 ext = uw_extinction();
    vec3 t = exp(-ext * dist);
    return color * t * exp(-ext * UW_EXT_FIXED) + uw_scatter() * (1.0 - t.g);
  }
#if DIMENSION == -1 && NETHER_FOG_RANGE > 0
  float fog_end = float(NETHER_FOG_RANGE);
  float fog_start = fog_end * (10.0 / 96.0);
  return mix(color, fc, saturate((dist * FOG_DENSITY - fog_start) / (fog_end - fog_start)));
#endif
#if DIMENSION == 1 && END_FOG > 0
  {
    // Fog colour is the sky function itself, so far terrain and the sky behind it never seam. LOD pixels take this path too.
    float band = 1.0 - abs(dir.y);
    band *= band;
    band *= band;
    float air = fog_airmass(cameraPosition.y, dir.y, dist, 44.0, 70.0);
    float od = 0.0006 * FOG_DENSITY * air * (0.5 + 1.5 * band);
#if END_FOG == 2
    float x = dist / 700.0;
    od += 3.0 * x * x * x * x;
#endif
    return mix(color, sky_radiance(dir), 1.0 - exp(-od));
  }
#endif
  return mix(color, fc, 1.0 - exp(-k * dist));
}

#endif

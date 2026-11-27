#ifndef INCLUDE_FOG
#define INCLUDE_FOG 1

#include "/include/sky/sky.glsl"
#include "/include/math.glsl"

// The one water absorption model (Beer-Lambert): extinction per block and channel, red dies first. Used by the water
// surface shading, the scene seen through the water (composite_blend) and the fog and sky seen from below.
vec3 water_extinction() {
  return vec3(0.30, 0.09, 0.05) * WATER_CLARITY;
}

// Water seen from above absorbs more than the underwater view, which keeps water_extinction(): a darker, bluer body, most
// visible under a low warm sun.
vec3 water_surface_extinction() {
  return water_extinction() * 1.7;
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
#if UW_NAT || UW_AVG || UW_CLEAR
#define UW_NIGHT_FLOOR 0.22
#define UW_NIGHT_SPAN 0.78
#else
#define UW_NIGHT_FLOOR 0.30
#define UW_NIGHT_SPAN 0.70
#endif
#else
#define UW_EXT_SCALE 1.0
#define UW_EXT_FIXED 2.0
#define UW_NIGHT_FLOOR 0.15
#define UW_NIGHT_SPAN 0.85
#endif

// UNDERWATER_FOG_MODEL 1 multiplies the extinction by 1.8 at every VIS value, so VIS 0, 1 and 2 give 1.8, 0.9 and 0.59
// times the water extinction. The mirror, the window and the fog all read this one function.
#if UNDERWATER_FOG_MODEL == 1
vec3 uw_extinction() {
  return water_extinction() * (UW_EXT_SCALE * 1.8);
}
#else
vec3 uw_extinction() {
#if UNDERWATER_VIS == 0
  return water_extinction();
#else
  return water_extinction() * UW_EXT_SCALE;
#endif
}
#endif

// Extinction for the extra path of the mirror. UNDERWATER_CONSISTENT 1 uses the same extinction as the fog, 0 the full strength one.
vec3 uw_path_extinction() {
#if UNDERWATER_CONSISTENT
  return uw_extinction();
#else
  return water_extinction();
#endif
}

vec3 water_transmittance(float path) {
  return exp(-water_surface_extinction() * path);
}

// Single channel stand in for a transmittance, the weight the alpha blend of the water layer applies to the scene.
float water_trans_scalar(vec3 t) {
  return dot(t, vec3(0.2, 0.45, 0.35));
}

// Typical wave slope of the lowest octave at WATER_WAVE_STRENGTH 1. The wave octaves start from it and the refraction
// offset caps the slope at three times it, so normals and refraction share one amplitude.
#define WATER_SLOPE_BASE 0.11

// Blue-green light that water scatters into the view. With UNDERWATER_FOG_MODEL 1 it is twice as bright and always
// follows the absorption to the eye depth (the depth tint, so UNDERWATER_DEPTH_TINT adds nothing on top of it).

vec3 uw_scatter() {
  vec3 s = vec3(0.015, 0.085, 0.115) * (UW_NIGHT_FLOOR + UW_NIGHT_SPAN * day_factor());
#if UNDERWATER_FOG_MODEL == 1
  s *= 2.0;
#endif
#if (UNDERWATER_DEPTH_TINT || UNDERWATER_FOG_MODEL == 1) && !defined(LOD_PATH)
  s *= exp(-uw_extinction() * ((1.0 - uwSky) * 9.0));
#endif
  return s;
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

#if DIMENSION == -1
// 0 to 1 weight of a lava lit surface (block light), set by the opaque lighting pass before fog_apply. Warms the haze in
// front of that surface. Other callers leave it at 0.
float nether_heat = 0.0;

float nether_hash(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.zyx + 31.32);
  return fract((p.x + p.y) * p.z);
}

// Smooth value noise, 0 to 1, one tap at a time. Cheap and needs no texture, so it also works in the Voxy path.
float nether_vnoise(vec3 p) {
  vec3 i = floor(p);
  vec3 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = mix(mix(nether_hash(i), nether_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
                mix(nether_hash(i + vec3(0.0, 1.0, 0.0)), nether_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
  float b = mix(mix(nether_hash(i + vec3(0.0, 0.0, 1.0)), nether_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
                mix(nether_hash(i + vec3(0.0, 1.0, 1.0)), nether_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
  return mix(a, b, f.z);
}

// Nether air over a path of length dist along dir. Tier 0: vanilla-like linear fog. Tier 1 and up: closed form height
// and distance fog, a warm layer near the lava level, dark ash that absorbs near the ceiling, and a ground fog with a
// flat top. Every term is a transmittance, so the scene is darkened and replaced, never only added to.
vec3 nether_fog(vec3 color, float dist, vec3 dir) {
#if NETHER_ATMOSPHERE == 0
  return mix(color, nether_fog_flat(), saturate((dist * FOG_DENSITY - 10.0) / 86.0));
#else
  float tm = 0.0;
#ifndef LOD_PATH
  tm = frameTimeCounter;
#endif
  float ph = tm * (6.2831853 / 180.0);
  vec3 ps = (cameraPosition + dir * (min(dist, 100.0) * 0.5)) * (1.0 / 80.0) + 0.4 * vec3(sin(ph), 0.0, cos(ph));
  float n = nether_vnoise(ps);
  float ym = nether_ray_y(dir.y, dist);
  float y0 = cameraPosition.y;
  // Haze paths start thin: under 60 blocks the path shrinks in proportion, so near rock keeps its black level.
  float dn = dist * min(1.0, dist * (1.0 / 60.0));
  float od_air = FOG_DENSITY * (1.0 + 0.3 * (n * 2.0 - 1.0)) * (0.0030 * dn + 0.0075 * fog_airmass(y0, dir.y, dn, 32.0, 56.0));
  float wr = dist * (1.0 / 192.0);
  wr *= wr;
  float od_wall = 5.0 * wr * wr;
  float od_pool = FOG_DENSITY * 0.035 * fog_airmass(y0, dir.y, dn, 38.0, 2.5);
  float k_i = NETHER_INTENSITY;
  float od_sulfur = FOG_DENSITY * 0.0045 * k_i * fog_airmass(y0, dir.y, dn, 62.0, 16.0) * (0.7 + 0.6 * n);
  float od_ash = FOG_DENSITY * 0.0075 * k_i * dist * smoothstep(55.0, 105.0, ym) * (0.6 + 0.8 * n);
  vec3 warm = nether_warm();
  float heat = nether_heat * nether_heat;
  vec3 warm_heat = warm * max(1.0, 0.075 / luma(warm));
  vec3 c_air = mix(mix(nether_palette(), warm, 0.45 * (1.0 - smoothstep(28.0, 95.0, ym))), warm_heat, 0.7 * nether_heat);
  vec3 c_pool = mix(warm, vec3(0.90, 0.80, 0.25) * luma(warm), 0.3) * 1.3;
  vec3 c_sulfur = vec3(0.95, 0.78, 0.22) * luma(warm) * (1.0 + 2.0 * nether_heat) * k_i;
  float t_air = exp(-(od_air + od_wall));
  vec3 res = color * t_air + c_air * (1.0 - t_air);
  float t_sulfur = exp(-od_sulfur);
  res = res * t_sulfur + c_sulfur * (1.0 - t_sulfur);
  float t_pool = exp(-od_pool);
  res = res * t_pool + c_pool * (1.0 - t_pool);
  float t_glow = t_air * t_sulfur * t_pool;
  vec3 c_glow = vec3(1.0, 0.48, 0.14) * (0.22 * k_i * (0.35 + 0.65 * (1.0 - smoothstep(55.0, 125.0, ym))));
  res += c_glow * (heat * (0.2 + 0.8 * (1.0 - t_glow)));
  float t_ash = exp(-od_ash);
  float band = smoothstep(52.0, 78.0, ym) * (1.0 - smoothstep(88.0, 112.0, ym));
  return res * t_ash + warm * (1.2 * k_i * band * (1.0 - t_ash));
#endif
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
  if (isEyeInWater == 1) {
    vec3 ext = uw_extinction();
    vec3 t = exp(-ext * dist);
#if UNDERWATER_FOG_MODEL == 1
    return color * t + uw_scatter() * (1.0 - t);
#else
    return color * t * exp(-ext * UW_EXT_FIXED) + uw_scatter() * (1.0 - t.g);
#endif
  }
#if DIMENSION == -1
  return nether_fog(color, dist, dir);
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

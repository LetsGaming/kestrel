#ifndef INCLUDE_FOG
#define INCLUDE_FOG 1

// Haze, distance fog and the view effects (lava, powder snow, blindness) applied to a shaded colour: fog_apply.
// Include after settings.glsl and uniforms.glsl.

#include "/include/sky/sky.glsl"
#include "/include/math.glsl"

#ifndef LOD_PATH
uniform float blindness;
uniform float darknessFactor;
#endif

#include "/include/water/optics.glsl"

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
  // A camera below start_y that looks up first crosses the part where the density is 1, then the falloff starts.
  float dbelow = (dy > 0.0 && y0 < start_y) ? min(d, (start_y - y0) / dy) : 0.0;
  float de = dfloor - dbelow;
  float x = k * de;
  float ex = abs(x) < 0.001 ? de : (1.0 - exp(-x)) / k;
  return exp(-a) * ex + (d - dfloor) + dbelow;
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
  float airR = fog_airmass(y0, dir.y, d, SEA_LEVEL, 150.0);
  float airM = fog_airmass(y0, dir.y, d, SEA_LEVEL, 40.0);
  vec3 od = haze * (0.00025 * vec3(0.31, 0.67, 1.0) * airR + 0.0002 * airM);
  vec3 t = exp(-od);
  vec3 sd = sun_dir_world();
  float c = max(dot(dir, sd), 0.0);
  float phase = 0.7 * fog_hg(c, mix(0.55, 0.35, rainStrength)) + 0.3 * fog_hg(c, -0.2);
  float sun_w = min(phase * 0.08, 0.35) * smoothstep(-0.02, 0.2, sd.y) * (1.0 - rainStrength);
  lin = (fc * 0.9 + vec3(1.0, 0.78, 0.5) * sun_w) * (1.0 - t);
  return t;
}

// Where the terrain ends: the range of the far terrain mod, or with LOD_RANGE_HINT 0 (no far terrain mod) the render distance.
float fog_range() {
  return LOD_RANGE_HINT == 0 ? far : float(LOD_RANGE_HINT);
}

// Sky pixels take the same haze over a fixed path of fog_range, so the lowest degrees of sky brighten toward
// the color the far terrain fades into. HORIZON_FOG 0 leaves the sky untouched.
vec3 fog_sky_air(vec3 sky, vec3 dir) {
  float w = saturate(HORIZON_FOG / 0.75);
  if (w <= 0.0) {
    return sky;
  }
  vec3 lin;
  vec3 t = fog_scatter(fog_range(), dir, fog_color_at(dir), lin);
  return mix(sky, sky * t + lin, w);
}

vec3 fog_sky(vec3 sky, vec3 dir) {
  return isEyeInWater == 1 ? sky : fog_sky_air(sky, dir);
}
#endif

#include "/include/sky/nether_fog.glsl"

// Share of the view that Blindness and Darkness leave. Light added after the fog pass is scaled by it.
float effect_clear() {
  return 1.0 - max(blindness, darknessFactor);
}

// Lava (isEyeInWater 2), powder snow (3), Blindness and Darkness end the view after a short range.
vec3 effect_fog(vec3 color, float dist) {
  if (isEyeInWater == 2) {
    return mix(color, vec3(0.55, 0.09, 0.005), smoothstep(0.25, 1.5, dist));
  }
  if (isEyeInWater == 3) {
    return mix(color, vec3(0.6, 0.7, 0.8), smoothstep(0.0, 2.5, dist));
  }
  float hide = max(blindness * smoothstep(1.0, 6.0, dist), darknessFactor * smoothstep(4.0, 15.0, dist));
  return color * (1.0 - hide);
}

// pos is the camera relative world position, dir the normalized view direction in world space.
// Overworld: Rayleigh and Mie extinction multiply the terrain color (it keeps its hue), the lost light is replaced by
// sky colored in-scatter, and the last part of the far terrain range melts into the sky so the world has no hard end.
// Vanilla and LOD pixels use the same call.
vec3 fog_world(vec3 color, float dist, vec3 dir) {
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
      float e = smoothstep(1.0 - edge_w, 1.0, dist / fog_range());
      res = mix(res, fc, e * e);
    }
    return res;
  }
#endif
  float k = FOG_DENSITY * 0.0004 * (1.0 + rainStrength * 7.0);
  if (isEyeInWater == 1) {
    vec3 ext = uw_extinction();
    vec3 t = exp(-ext * dist);
    return color * t * exp(-ext * UW_EXT_FIXED) + uw_scatter() * (1.0 - t.g);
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

vec3 fog_apply(vec3 color, vec3 pos, vec3 dir) {
  float dist = length(pos);
  return effect_fog(fog_world(color, dist, dir), dist);
}

#endif

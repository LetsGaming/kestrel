#ifndef INCLUDE_WATER_SLOPE
#define INCLUDE_WATER_SLOPE 1

// The water wave slope field, shared by the water layer (water.glsl) and the underwater sky window (water_view.glsl).
// Include after settings.glsl and uniforms.glsl.

#ifndef LOD_PATH
#include "/include/math.glsl"
#include "/include/sky/fog.glsl"
#include "/include/lighting/ripples.glsl"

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
// The field is tuned toward a calm ripple. The domain warp is weaker (it bends every octave by the same
// distance, which is many wavelengths for the short ones and shows as marbled swirls), the octaves after the third lose
// amplitude with their wavelength (a flat slope spectrum reads as noise), and the short ones fade out nearer to the
// camera. The slope is a little lower overall.
#define WATER_WARP 0.4
#define WATER_TILT 0.84
#define WATER_FADE_NEAR 1.5
#define WATER_FADE_NEAR_BASE 10.0
#define WATER_FADE_FAR 6.0
#define WATER_FADE_FAR_BASE 14.0
#define WATER_SLOPE_SCALE 0.85

// Octaves i0 up to i1 (exclusive) of the field at the time base t; water_slope below takes all of them.
vec2 water_slope_range_t(vec2 wp, float t, float fp, float dist, int i0, int i1) {
  t *= WATER_WAVE_SPEED;
  const vec2 flow = vec2(0.94, 0.34);
  vec2 p0 = wp + WATER_WARP * vec2(sin(wp.y * 0.19 + t * 0.11), sin(wp.x * 0.16 - t * 0.09 + 1.7));
  float gust = 0.8 + 0.2 * sin(dot(wp, vec2(0.061, 0.047)) + t * 0.07);
  float rk = 1.0 + 1.3 * rainStrength;
  float spread = 0.5 + 0.5 * rainStrength;
  vec2 s = vec2(0.0);
  float k = 0.62 * pow(1.42, float(i0));
  float sa = WATER_SLOPE_BASE * 0.8 * pow(0.97, float(i0));
  for (int i = i0; i < i1; i++) {
    float wl = 6.2832 / k;
    float fade = (1.0 - smoothstep(1.26 / k, 3.14 / k, fp)) * far_fade(dist, WATER_FADE_NEAR * wl + WATER_FADE_NEAR_BASE, WATER_FADE_FAR * wl + WATER_FADE_FAR_BASE);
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
    sa *= (i >= 2 ? 0.97 * WATER_TILT : 0.97);
  }
  s *= WATER_WAVE_STRENGTH * WATER_OCTAVE_GAIN * WATER_SLOPE_SCALE * (1.0 + 0.6 * rainStrength);
  return s / max(1.0, length(s) / 0.7);
}

// frameTimeCounter wraps at 3600 s, and the drift and the wave phases are not periodic over it, so the whole field would
// re-roll at once. For WATER_WRAP_FADE seconds after the wrap the field is blended from the old time base (t + 3600) to the
// new one. The branch is uniform and costs nothing outside the window; the loop compiles the field once.
const float WATER_WRAP_FADE = 30.0;
vec2 water_slope_range(vec2 wp, float t, float fp, float dist, int i0, int i1) {
  float k = smoothstep(0.0, WATER_WRAP_FADE, t);
  if (k >= 1.0) {
    return water_slope_range_t(wp, t, fp, dist, i0, i1);
  }
  vec2 acc = vec2(0.0);
  for (int i = 0; i < 2; i++) {
    acc += (i == 0 ? 1.0 - k : k) * water_slope_range_t(wp, i == 0 ? t + 3600.0 : t, fp, dist, i0, i1);
  }
  return acc;
}

vec2 water_slope(vec2 wp, float t, float fp, float dist) {
  return water_slope_range(wp, t, fp, dist, 0, WATER_OCTAVES);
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

#endif

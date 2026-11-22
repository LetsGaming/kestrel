#ifndef INCLUDE_EXPOSURE
#define INCLUDE_EXPOSURE 1

#include "/include/math.glsl"
#include "/include/post/post_uniforms.glsl"

#define EXPOSURE_TARGET 0.205
#define EXPOSURE_MIN_GAIN 0.80
#define EXPOSURE_DAY_GAIN 1.35
#define EXPOSURE_NIGHT_GAIN 3.2
#define EXPOSURE_FLOOR 0.0025
#define EXPOSURE_ENCLOSED_GAIN 1.60
#define EXPOSURE_HIGHLIGHT_CLAMP 4.0
#define EXPOSURE_LOG_RANGE 4.0

// Only composite4 and composite5 define EXPOSURE_STATE_IMAGE (they are #version 430). Other includers get an empty state.
#if EXPOSURE_MODE == 1 && defined(EXPOSURE_STATE_IMAGE)
// 1x1 persistent image (shaders.properties, image.exposurestate). Not a colortex, so Iris flip and clear rules do not apply.
layout(rgba8) uniform image2D exposurestate;

vec4 exposure_state_read() {
  return imageLoad(exposurestate, ivec2(0, 0));
}
#else
vec4 exposure_state_read() {
  return vec4(0.0);
}
#endif

float exposure_day_weight() {
#if DIMENSION == 0
  return smoothstep(-0.12, 0.20, sin(sunAngle * 6.2831853));
#else
  return 1.0;
#endif
}

float exposure_enclosed() {
  return 1.0 - smoothstep(0.15, 0.70, float(eyeBrightnessSmooth.y) / 240.0);
}

// 240 taps spread over the frame with a per frame offset. Luma is clamped before averaging so a few very bright
// pixels (torches, the sun disc) cannot pull the result; the log average keeps dark scenes from reading as mid grey.
float exposure_measure() {
  vec2 res = vec2(viewWidth, viewHeight);
  float phase = float(frameCounter % 64);
  vec2 off = vec2(fract(phase * 0.754877666), fract(phase * 0.569840291));
  float sum_a = 0.0;
  float sum_l = 0.0;
  float wsum = 0.0;
  for (int j = 0; j < 12; j++) {
    for (int i = 0; i < 20; i++) {
      vec2 u = (vec2(float(i), float(j)) + off) / vec2(20.0, 12.0);
      ivec2 p = min(ivec2(u * res), ivec2(res) - ivec2(1));
      float l = min(luma(texelFetch(colortex0, p, 0).rgb), EXPOSURE_HIGHLIGHT_CLAMP);
      vec2 d = u - vec2(0.5);
      float w = exp(-2.0 * dot(d, d));
      sum_a += l * w;
      sum_l += log2(max(l, 0.001)) * w;
      wsum += w;
    }
  }
  float arith = sum_a / wsum;
  float geo = exp2(sum_l / wsum);
  return 0.5 * (arith + geo);
}

// Returns log2 of the exposure gain. The time constant is in seconds of frameTime and is the same for up and down.
float exposure_step(float prev_log2, bool prev_valid) {
  float day_w = exposure_day_weight();
  float open_max = mix(EXPOSURE_NIGHT_GAIN, EXPOSURE_DAY_GAIN, day_w);
  float max_gain = mix(open_max, max(open_max, EXPOSURE_ENCLOSED_GAIN), exposure_enclosed());
  float avg = exposure_measure();
  float target_gain = clamp(EXPOSURE_TARGET / max(avg, 0.0001), EXPOSURE_MIN_GAIN, max_gain);
  float target_log2 = log2(target_gain);
  float dt = clamp(frameTime, 0.0, 0.25);
  float k = prev_valid ? 1.0 - exp(-dt / max(UW_ADAPT_TIME, 0.05)) : 1.0;
  return mix(prev_log2, target_log2, k);
}

float exposure_decode(vec4 s) {
  float u = (floor(s.r * 255.0 + 0.5) * 256.0 + floor(s.g * 255.0 + 0.5)) / 65535.0;
  return u * (2.0 * EXPOSURE_LOG_RANGE) - EXPOSURE_LOG_RANGE;
}

vec4 exposure_encode(float e) {
  float u = floor(clamp((e + EXPOSURE_LOG_RANGE) / (2.0 * EXPOSURE_LOG_RANGE), 0.0, 1.0) * 65535.0 + 0.5);
  float hi = floor(u / 256.0);
  float lo = u - hi * 256.0;
  return vec4(hi / 255.0, lo / 255.0, 0.0, 1.0);
}

#if EXPOSURE_MODE == 1 && defined(EXPOSURE_STATE_IMAGE)
// Alpha 1 marks a valid state; a never written image reads alpha 0. One fragment per frame calls this (composite5).
void exposure_state_write() {
  vec4 prev = exposure_state_read();
  bool valid = prev.a > 0.5;
  float e_prev = valid ? exposure_decode(prev) : 0.0;
  vec4 next = exposure_encode(exposure_step(e_prev, valid));
#if DEBUG_VIEW == 14
  next.b = float(frameCounter & 255) / 255.0;
#endif
  imageStore(exposurestate, ivec2(0, 0), next);
}
#endif

// Cool night floor, applied in both exposure modes.
vec3 exposure_floor(vec3 c) {
#if DIMENSION == 0
  float amount = EXPOSURE_FLOOR * (1.0 - exposure_day_weight()) * clamp(float(eyeBrightnessSmooth.y) / 240.0, 0.0, 1.0);
  if (amount <= 0.0) {
    return c;
  }
  vec3 tint = vec3(0.80, 0.95, 1.20);
  return c + tint * amount * exp(-luma(c) / (amount * 6.0));
#else
  return c;
#endif
}

// Fixed gain while the camera is under water. It is binary, so it steps once on entering the water. The step is small
// (0.15 EV or 0.35 EV) and lands with the fog change of the same frame.
float uw_exposure_lift() {
#if UNDERWATER_VIS == 0
  return 1.0;
#else
  return isEyeInWater == 1 ? exp2(UNDERWATER_VIS == 1 ? 0.15 : 0.35) : 1.0;
#endif
}

// Scalar gain of the adaptive arm, or the fixed gain when the state is missing.
float exposure_gain() {
  float gain = GRADE_EXPOSURE * uw_exposure_lift();
#if EXPOSURE_MODE == 1
  vec4 s = exposure_state_read();
  if (s.a > 0.5) {
    gain *= exp2(exposure_decode(s));
  }
#endif
  return gain;
}

#if DEBUG_VIEW == 13
vec3 exposure_debug_view() {
#if EXPOSURE_MODE == 1
  vec4 s = exposure_state_read();
  if (s.a > 0.5) {
    float e = exposure_decode(s);
    float level = 0.25 + 0.75 * saturate((e - log2(EXPOSURE_MIN_GAIN)) / 1.0);
    bool pinned = e < log2(EXPOSURE_MIN_GAIN) + 0.02;
    return pinned ? vec3(1.0, 0.0, 0.0) * level : vec3(0.0, 1.0, 0.0) * level;
  }
#endif
  return vec3(0.0, 0.0, 0.5);
}
#endif

#if DEBUG_VIEW == 14
// Top band: compile-time EXPOSURE_MODE. Middle: raw state alpha. Bottom: frame counter canary in the state blue channel.
vec3 exposure_canary_view(ivec2 px) {
  float third = float(px.y) / max(float(viewHeight), 1.0);
#if EXPOSURE_MODE != 1
  return vec3(1.0, 0.0, 0.0);
#else
  if (third >= 2.0 / 3.0) {
    return vec3(0.0, 1.0, 0.0);
  }
  vec4 s = exposure_state_read();
  if (third >= 1.0 / 3.0) {
    if (s.a > 0.5) {
      return vec3(0.0, 1.0, 0.0);
    }
    return s.a > 0.0 ? vec3(1.0, 1.0, 0.0) : vec3(0.0);
  }
  int seen = int(floor(s.b * 255.0 + 0.5));
  if (seen == 0 && s.a == 0.0) {
    return vec3(1.0, 0.0, 0.0);
  }
  return seen == ((frameCounter - 1) & 255) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 1.0, 0.0);
#endif
}
#endif

vec3 exposure_apply(vec3 c) {
  float gain = GRADE_EXPOSURE * uw_exposure_lift();
#if EXPOSURE_MODE == 1
  vec4 s = exposure_state_read();
  if (s.a > 0.5) {
    gain *= exp2(exposure_decode(s));
  }
#endif
  c *= gain;
  return exposure_floor(c);
}

#endif

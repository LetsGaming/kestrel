#define EXPOSURE_STATE_IMAGE 1
#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/color.glsl"
#include "/include/noise.glsl"
#include "/include/post/exposure.glsl"
#include "/include/post/tonemap.glsl"
#include "/include/post/bloom.glsl"

layout(location = 0) out vec4 out_ldr;

#if DEBUG_VIEW >= 16 && DEBUG_VIEW <= 19
// Sky stage in exposed linear light. The lighting pass writes views 16 and 17, view 18 is its plain output, view 19
// adds the bloom.
vec3 sky_stage_color(ivec2 p) {
  ivec2 q = clamp(p, ivec2(0), textureSize(colortex0, 0) - 1);
  vec3 c = exposure_apply(texelFetch(colortex0, q, 0).rgb);
#if DEBUG_VIEW == 19
  c = bloom_apply(c, (vec2(q) + 0.5) / vec2(textureSize(colortex0, 0)));
#endif
  return c;
}

// Ten times the display difference to the mean of a 5 by 5 grid of taps 24 px apart (a 96 px window), around grey. A
// flat plateau stays grey, a step shows as a jump of ten times its size.
vec3 sky_stage_view(ivec2 px) {
  vec3 mean = vec3(0.0);
  for (int j = -2; j <= 2; j++) {
    for (int i = -2; i <= 2; i++) {
      mean += sky_stage_color(px + ivec2(i, j) * 24);
    }
  }
  mean /= 25.0;
  return vec3(0.5) + 10.0 * (linear_to_display(sky_stage_color(px)) - linear_to_display(mean));
}
#endif

#if DEBUG_VIEW >= 21 && DEBUG_VIEW <= 24
int dbg_row(ivec2 p) {
  return int(floor((1.0 - (float(p.y) + 0.5) / viewHeight) * 8.0));
}

// Number as colour: red is the integer part over 255, green the fraction, blue 1 above 255 and 0.5 below zero.
vec3 dbg_num(float v) {
  float i = floor(clamp(v, 0.0, 255.0));
  return vec3(i / 255.0, i >= 255.0 ? 0.0 : fract(v), v >= 256.0 ? 1.0 : (v < 0.0 ? 0.5 : 0.0));
}
#endif

#if DEBUG_VIEW == 21
uniform float fogStart;
uniform float fogEnd;

// Rows from the top: fogColor as given, fogColor read as linear and shown, fogStart, fogEnd, five vanilla Nether fog colours.
vec3 fog_state_view(ivec2 p) {
  int row = dbg_row(p);
  if (row == 0) {
    return fogColor;
  } else if (row == 1) {
    return linear_to_display(fogColor);
  } else if (row == 2) {
    return dbg_num(fogStart);
  } else if (row == 3) {
    return dbg_num(fogEnd);
  } else if (row == 4) {
    int col = int(floor(float(p.x) / viewWidth * 5.0));
    vec3 refs[5] = vec3[5](vec3(51.0, 8.0, 8.0), vec3(51.0, 3.0, 3.0), vec3(26.0, 5.0, 26.0), vec3(27.0, 71.0, 69.0), vec3(104.0, 95.0, 112.0));
    return refs[clamp(col, 0, 4)] / 255.0;
  }
  return vec3(0.0);
}
#endif

#if DEBUG_VIEW == 23
uniform float endFlashIntensity;
uniform float previousEndFlashIntensity;
uniform vec3 endFlashPosition;

// Rows from the top: endFlashIntensity, previousEndFlashIntensity, flash direction as 0.5 + 0.5 * normalized (black when zero),
// length of endFlashPosition, green when the intensity is above 1e-5 and red when not.
vec3 flash_state_view(ivec2 p) {
  int row = dbg_row(p);
  if (row == 0) {
    return dbg_num(endFlashIntensity);
  } else if (row == 1) {
    return dbg_num(previousEndFlashIntensity);
  } else if (row == 2) {
    float l = length(endFlashPosition);
    return l > 0.0001 ? endFlashPosition / l * 0.5 + 0.5 : vec3(0.0);
  } else if (row == 3) {
    return dbg_num(length(endFlashPosition));
  } else if (row == 4) {
    return endFlashIntensity > 0.00001 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
  }
  return vec3(0.0);
}
#endif

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
  vec3 c = texelFetch(colortex0, px, 0).rgb;
  c = exposure_apply(c);
  c = bloom_apply(c, (vec2(px) + 0.5) / vec2(textureSize(colortex0, 0)));
  c = grade_shade(c, exposure_day_weight());
  c = tonemap_apply(c);
  c = grade_compress(c);
  float boost_scale = 1.0 - 0.6 * rainStrength;
  c = grade_saturation(c, boost_scale);
  c = grade_vibrance(c, boost_scale);
  c = linear_to_display(c);
  float flags = 1.0;
#if TAA_ENABLED
  flags = texelFetch(colortex2, px, 0).a;
#endif
#if GRADE_DITHER
  // The only dither of the pipeline: colortex2 is RGBA8, and TAA and FXAA read it, so it must be dithered here.
  c += dither_tpdf(px, frameCounter) * mix(2.0, 1.0, smoothstep(0.1, 0.45, luma(c))) / 255.0;
#endif
#if DEBUG_VIEW >= 16 && DEBUG_VIEW <= 19
  c = sky_stage_view(px);
#elif DEBUG_VIEW == 13
  c = exposure_debug_view();
#elif DEBUG_VIEW == 14
  c = exposure_canary_view(px);
#elif DEBUG_VIEW == 21
  c = fog_state_view(px);
#elif DEBUG_VIEW == 22
  c = texelFetch(depthtex1, px, 0).r >= 1.0 ? vec3(0.0, 0.0, 1.0) : texelFetch(colortex0, px, 0).rgb;
#elif DEBUG_VIEW == 23
  c = flash_state_view(px);
#elif DEBUG_VIEW == 24 || DEBUG_VIEW == 25 || DEBUG_VIEW == 29 || DEBUG_VIEW == 30 || DEBUG_VIEW == 31 || DEBUG_VIEW == 32 || DEBUG_VIEW == 33 || DEBUG_VIEW == 34 || DEBUG_VIEW == 35 || DEBUG_VIEW == 36 || DEBUG_VIEW == 37
  c = linear_to_display(saturate(texelFetch(colortex0, px, 0).rgb));
#endif
  out_ldr = vec4(saturate(c), flags);
}

#endif

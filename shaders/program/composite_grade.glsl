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
#endif
  out_ldr = vec4(saturate(c), flags);
}

#endif

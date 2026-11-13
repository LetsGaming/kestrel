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
#if GRADE_DITHER && !TAA_ENABLED && !AA_FXAA
  c += (blue(px, frameCounter) - 0.5) * mix(3.0, 1.0, saturate(luma(c) * 8.0)) / 255.0;
#endif
  out_ldr = vec4(saturate(c), flags);
}

#endif

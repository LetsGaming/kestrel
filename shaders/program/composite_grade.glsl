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

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
  vec3 c = texelFetch(colortex0, px, 0).rgb;
  c = exposure_apply(c);
  c = bloom_apply(c, (vec2(px) + 0.5) / vec2(textureSize(colortex0, 0)));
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
  // The only dither of the pipeline: colortex2 is RGBA8, and TAA and FXAA read it, so it must be dithered here.
  c += dither_tpdf(px, frameCounter) * mix(2.0, 1.0, smoothstep(0.1, 0.45, luma(c))) / 255.0;
  out_ldr = vec4(saturate(c), flags);
}

#endif

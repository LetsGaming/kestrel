#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/noise.glsl"

layout(location = 0) out vec4 out_screen;

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
#if TAA_ENABLED || AA_FXAA
  vec3 shown = texelFetch(colortex3, px, 0).rgb;
#if GRADE_DITHER
  shown += vec3(blue(px, frameCounter) - 0.5) * (1.0 / 255.0);
#endif
  out_screen = vec4(saturate(shown), 1.0);
#else
  out_screen = vec4(texelFetch(colortex2, px, 0).rgb, 1.0);
#endif
}

#endif

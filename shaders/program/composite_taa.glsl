#define EXPOSURE_STATE_IMAGE 1
#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#if TAA_ENABLED || AA_FXAA
#include "/program/fullscreen.glsl"
#else
in vec3 vaPosition;

// Exposure only: the pass writes the state image from one fragment, so the quad covers the pixel (0, 0) alone.
void main() {
  vec2 s = step(vec2(0.5), vaPosition.xy);
  gl_Position = vec4(s * 2.0 / vec2(viewWidth, viewHeight) - 1.0, 0.0, 1.0);
}
#endif

#else

#include "/include/math.glsl"
#include "/include/noise.glsl"
#include "/include/post/exposure.glsl"
#include "/include/post/taa.glsl"
#include "/include/post/fxaa.glsl"

// colortex5 is the TAA history, which only TAA reads, so it is a draw buffer with TAA only (composite5.fsh).
#if TAA_ENABLED
layout(location = 0) out vec4 out_state;
layout(location = 1) out vec4 out_display;
#else
layout(location = 0) out vec4 out_display;
#endif

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
  bool state_px = (px.x == 0 && px.y == 0);
  out_display = vec4(0.0, 0.0, 0.0, 1.0);

#if TAA_ENABLED
  vec3 hist_rgb;
  float depth_code;
  vec3 shown;
  taa_resolve(px, hist_rgb, depth_code, shown);
  out_state = vec4(hist_rgb, depth_code);
#elif AA_FXAA
  vec3 shown = fxaa_lite(px);
#else
  if (!state_px) {
    discard;
  }
#endif

#if TAA_ENABLED || AA_FXAA
  out_display = vec4(saturate(shown), 1.0);
#endif

#if EXPOSURE_MODE == 1
  if (state_px) {
    exposure_state_write();
  }
#endif
}

#endif

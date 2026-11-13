#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/post/exposure.glsl"
#include "/include/post/bloom.glsl"

layout(location = 0) out vec4 out_level;

// BLOOM_PASS 1: colortex0 to colortex6. 2: colortex6 to colortex7. 3: colortex7 to colortex8 (quality 2 only).
void main() {
  out_level = vec4(0.0);
  if (BLOOM_INTENSITY <= 0.0) {
    discard;
  }
#if BLOOM_PASS == 1
  float gain = exposure_gain();
  out_level = vec4(hdr_safe(bloom_down(colortex0, gl_FragCoord.xy, BLOOM_RATIO_1, gain)), 1.0);
#elif BLOOM_PASS == 2
  out_level = vec4(hdr_safe(bloom_down(colortex6, gl_FragCoord.xy, 4, 0.0)), 1.0);
#else
  out_level = vec4(hdr_safe(bloom_down(colortex7, gl_FragCoord.xy, 4, 0.0)), 1.0);
#endif
}

#endif

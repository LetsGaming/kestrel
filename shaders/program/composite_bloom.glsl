#if BLOOM_PASS == 1
#define EXPOSURE_STATE_IMAGE 1
#endif
#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/post/exposure.glsl"
#include "/include/post/bloom.glsl"
#include "/include/water/packed.glsl"

layout(location = 0) out vec4 out_level;

#if BLOOM_PASS == 1 && DIMENSION == 0 && WATER_QUALITY >= 1
uniform sampler2D colortex11;
#endif

#if SKYMAP_DEV_IDLE > 0 && BLOOM_PASS == 1 && DIMENSION == 0 && WATER_QUALITY >= 1 && REFLECTIONS > 0
#define SKYMAP_SEEN_WRITER 1
#include "/include/sky/skymap_seen.glsl"
#endif

// BLOOM_PASS 1: colortex0 to colortex6. 2: colortex6 to colortex7. 3: colortex7 to colortex8.
void main() {
  out_level = vec4(0.0);
#ifdef SKYMAP_SEEN_WRITER
  // One water tap per 4 by 4 pixels of this half size pass. Before the discard, so it runs with bloom off.
  ivec2 seen_px = ivec2(gl_FragCoord.xy);
  if ((seen_px.x & 3) == 0 && (seen_px.y & 3) == 0 &&
      texelFetch(colortex11, min(seen_px * BLOOM_RATIO_1, textureSize(colortex11, 0) - 1), 0).r >= WATER_PK_MIN) {
    skymap_seen_mark();
  }
#endif
  if (BLOOM_I <= 0.0) {
    discard;
  }
#if BLOOM_PASS == 1
  float gain = exposure_gain();
#if DIMENSION == 0 && WATER_QUALITY >= 1
  vec2 wq = gl_FragCoord.xy * float(BLOOM_RATIO_1);
  bloom_water_k = 0.0;
  for (int i = 0; i < 4; i++) {
    bloom_water_k += step(WATER_PK_MIN, texelFetch(colortex11, clamp(ivec2(wq + vec2(i & 1, i >> 1) * 2.0 * float(BLOOM_RATIO_1) - float(BLOOM_RATIO_1)), ivec2(0), textureSize(colortex11, 0) - 1), 0).r) * 0.25;
  }
#endif
  out_level = vec4(hdr_safe(bloom_down(colortex0,gl_FragCoord.xy, BLOOM_RATIO_1, gain)), 1.0);
#elif BLOOM_PASS == 2
  out_level = vec4(hdr_safe(bloom_down(colortex6, gl_FragCoord.xy, 4, 0.0)), 1.0);
#else
  out_level = vec4(hdr_safe(bloom_down(colortex7, gl_FragCoord.xy, 4, 0.0)), 1.0);
#endif
}

#endif

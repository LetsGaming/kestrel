#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/post/taa.glsl"
#include "/include/math.glsl"
#include "/include/color.glsl"

// Overlay programs write colortex2 with blending set in shaders.properties, and keep the flag bits in alpha.
// GBUF_GLINT adds the enchantment glint to the stored albedo. Without it (damaged block) the blend multiplies the crack texture into it.
// The hand is lit forward and its picture sits in colortex3 over the deferred result, so the glint of a held item is added there too
// (colortex3 gets zero for every other draw, and its alpha stays).

#ifdef STAGE_VERTEX

in vec3 vaPosition;
in vec4 vaColor;
in vec2 vaUV0;

out vec2 v_uv;
out vec4 v_color;
#ifdef GBUF_GLINT
out float v_hand;
#endif

#if defined(GBUF_GLINT) && defined(MC_RENDER_STAGE_HAND_SOLID) && defined(MC_RENDER_STAGE_HAND_TRANSLUCENT)
uniform int renderStage;
#define OVERLAY_HAND_CHECK 1
#endif

void main() {
  gl_Position = projectionMatrix * modelViewMatrix * vec4(vaPosition + chunkOffset, 1.0);
  bool jitter = true;
#ifdef OVERLAY_HAND_CHECK
  jitter = renderStage != MC_RENDER_STAGE_HAND_SOLID && renderStage != MC_RENDER_STAGE_HAND_TRANSLUCENT;
#endif
  if (jitter) {
    gl_Position.xy += taa_jitter_ndc() * gl_Position.w;
  }
#ifdef GBUF_GLINT
  v_hand = jitter ? 0.0 : 1.0;
#endif
  v_uv = vaUV0;
  v_color = vaColor;
}

#else

uniform sampler2D gtexture;
uniform float frameTimeCounter;

in vec2 v_uv;
in vec4 v_color;
#ifdef GBUF_GLINT
in float v_hand;
#endif

layout(location = 0) out vec4 out_c2;
#ifdef GBUF_GLINT
layout(location = 1) out vec4 out_c3;
#endif

void main() {
  vec4 tex = texture(gtexture, v_uv) * v_color;
#ifdef GBUF_GLINT
  float pulse = 0.75 + 0.25 * sin(frameTimeCounter * wrap_rate(2.5));
  out_c2 = vec4(tex.rgb * (0.55 * pulse), 0.0);
  out_c3 = v_hand > 0.5 ? vec4(srgb_to_linear(tex.rgb * (0.55 * pulse)), 0.0) : vec4(0.0);
#else
  if (tex.a < 0.1) {
    discard;
  }
  out_c2 = vec4(texture(gtexture, v_uv).rgb, 0.0);
#endif
}

#endif

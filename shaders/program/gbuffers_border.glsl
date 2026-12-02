#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/post/taa.glsl"
#include "/include/math.glsl"
#include "/include/color.glsl"
#include "/include/sky/fog.glsl"

// The world border. gbuffers_textured is the Iris program of the border only, and the border is drawn after the lighting
// pass, so it is added to the forward colortex3. shaders.properties sets the additive blend, which keeps the coverage alpha.

#ifdef STAGE_VERTEX

in vec3 vaPosition;
in vec4 vaColor;
in vec2 vaUV0;

uniform mat4 textureMatrix;

out vec2 v_uv;
out vec4 v_color;

void main() {
  gl_Position = projectionMatrix * modelViewMatrix * vec4(vaPosition + chunkOffset, 1.0);
  gl_Position.xy += taa_jitter_ndc() * gl_Position.w;
  // The game scrolls the pattern with the texture matrix.
  v_uv = (textureMatrix * vec4(vaUV0, 0.0, 1.0)).xy;
  v_color = vaColor;
}

#else

uniform sampler2D gtexture;

in vec2 v_uv;
in vec4 v_color;

layout(location = 0) out vec4 out_c3;

void main() {
  vec4 tex = texture(gtexture, v_uv) * v_color;
  if (tex.a < 0.004) {
    discard;
  }
  out_c3 = vec4(srgb_to_linear(tex.rgb) * (tex.a * effect_clear()), 0.0);
}

#endif

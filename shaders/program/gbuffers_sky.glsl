#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

in vec3 vaPosition;

void main() {
  gl_Position = projectionMatrix * modelViewMatrix * vec4(vaPosition, 1.0);
}

#else

layout(location = 0) out vec4 out_color;

void main() {
  out_color = vec4(0.0);
  discard;
}

#endif

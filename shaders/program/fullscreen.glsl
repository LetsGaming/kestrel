in vec3 vaPosition;

void main() {
  vec2 s = step(vec2(0.5), vaPosition.xy);
  gl_Position = vec4(s * 2.0 - 1.0, 0.0, 1.0);
}

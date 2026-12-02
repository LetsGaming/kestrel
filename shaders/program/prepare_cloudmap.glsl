#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/post/post_uniforms.glsl"
#define CS_MAP_WRITE
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds.glsl"

layout(location = 0) out vec4 out_map;

// Writes colortex13, the cloud shadow map (see clouds.glsl). The size is fixed (size.buffer.colortex13), not a fraction
// of the screen.
void main() {
#ifdef CS_MAP_ON
  if (cloud_shadow_gate() <= 0.0) {
    out_map = vec4(0.0);
    return;
  }
  out_map = cloud_shadow_map_texel(ivec2(gl_FragCoord.xy));
#else
  out_map = vec4(0.0);
#endif
}

#endif

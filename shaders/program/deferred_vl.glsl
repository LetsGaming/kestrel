#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#define VL_MARCH_PASS
#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/post/taa.glsl"
// frameCounter is redefined to 0 below when TAA is off, so the march noise reads it through a function made first.
int vl_frame_index() {
  return frameCounter;
}
#if !TAA_ENABLED
#define frameCounter 0
#endif
#include "/include/noise.glsl"
#include "/include/post/vl.glsl"

layout(location = 0) out vec4 out_vl;

// Reduced size target (colortex10, 1/VL_DIV per axis): rgb is the in-scattered sun light from the camera to the depth
// of the full size texel at the center of the block, capped at VL_MAX_DIST. a is that texel's capped view depth, for the
// depth aware upsample in the composite blend pass. Everything is zero when vl_gate() is zero.
void main() {
  vec4 res_out = vec4(0.0);
#ifdef VL_ACTIVE
  float gate = vl_gate();
  if (gate > 0.0) {
    vec2 res = vec2(viewWidth, viewHeight);
    ivec2 lp = ivec2(gl_FragCoord.xy);
    ivec2 px = min(lp * VL_DIV + VL_DIV / 2, ivec2(res) - 1);
    float depth = combined_depth(px);
    vec3 vp = view_pos_from_depth(taa_unjitter_uv((vec2(px) + 0.5) / res), depth);
    vec3 rel = view_to_world_rel(vp);
    vec3 dir = rel / max(length(rel), 0.0001);
    float t_end = depth < 1.0 ? min(length(rel), VL_MAX_DIST) : VL_MAX_DIST;
    // A sky ray with sky_fade 0.0 ends as min(v, cap) * 0.0 = 0.0, so the march is skipped.
    float sky_fade = 1.0 - smoothstep(0.40, 0.90, dir.y);
    vec3 v = vec3(0.0);
    if (depth < 1.0 || sky_fade > 0.0) {
      v = vl_march(dir, t_end, blue(lp, vl_frame_index())) * gate;
      v /= 1.0 + max(v.r, max(v.g, v.b)) * VL_SOFT_CAP;
      if (depth >= 1.0) {
        v = min(v, vec3(VL_SKY_CAP)) * sky_fade;
      }
    }
    res_out = vec4(hdr_safe(v), depth < 1.0 ? vl_depth_key(-vp.z) : VL_MAX_DIST);
  }
#endif
  out_vl = res_out;
}

#endif

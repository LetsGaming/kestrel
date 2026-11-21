#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#define DIMVOL_MARCH_PASS
#include "/include/math.glsl"
#include "/include/gbuffer.glsl"
#include "/include/space.glsl"
#include "/include/post/taa.glsl"
int dimvol_frame_index() {
  return frameCounter;
}
#if !TAA_ENABLED
#define frameCounter 0
#endif
#include "/include/noise.glsl"
#include "/include/post/dimvol.glsl"

layout(location = 0) out vec4 out_vol;

// Reduced size target (colortex10, 1/DIMVOL_DIV per axis): rgb is the light scattered along the ray to the depth of the
// full size texel at the center of the block. a is that texel's capped view depth, for the depth aware upsample.
void main() {
  vec4 res_out = vec4(0.0);
#ifdef DIMVOL_ACTIVE
  if (isEyeInWater == 0) {
    vec2 res = vec2(viewWidth, viewHeight);
    ivec2 lp = ivec2(gl_FragCoord.xy);
    ivec2 px = min(lp * DIMVOL_DIV + DIMVOL_DIV / 2, ivec2(res) - 1);
    float depth = combined_depth(px);
    vec3 vp = view_pos_from_depth(taa_unjitter_uv((vec2(px) + 0.5) / res), depth);
    vec3 rel = view_to_world_rel(vp);
    float dist = length(rel);
    vec3 dir = rel / max(dist, 0.0001);
    float t_end = depth < 1.0 ? min(dist, DIMVOL_MAX_DIST) : DIMVOL_MAX_DIST;
    float jit = blue(lp, dimvol_frame_index());
    vec3 v = dimvol_march(dir, t_end, jit);
#if DEBUG_VIEW != 30
    v /= 1.0 + max(v.r, max(v.g, v.b)) * DIMVOL_SOFT_CAP * 4.0;
#endif
#if DEBUG_VIEW == 30
    v = vec3(v.r);
#endif
    res_out = vec4(hdr_safe(v), depth < 1.0 ? dimvol_depth_key(-vp.z) : DIMVOL_MAX_DIST);
  }
#endif
  out_vol = res_out;
}

#endif

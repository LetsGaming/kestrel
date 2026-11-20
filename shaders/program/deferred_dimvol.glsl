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

#if DIMENSION == -1
#define DIMVOL_GATHER 12
#define DIMVOL_GATHER_RADIUS 220.0

// Emitter strength, distance and height of the full size texel q. A texel counts as an emitter when it is a lava
// (emissive) surface or is lit by a strong block light.
void dimvol_lava_tap(ivec2 q, vec2 res, out float k, out float d, out float y) {
  k = 0.0;
  d = 0.0;
  y = 31.0;
  float dep = combined_depth(q);
  if (dep >= 1.0) {
    return;
  }
  vec3 n;
  vec2 lm;
  vec3 albedo;
  float ao;
  int material;
  int flags;
  decode_gbuffer(texelFetch(colortex1, q, 0), texelFetch(colortex2, q, 0), n, lm, albedo, ao, material, flags);
  if ((flags & (GB_FLAG_HAND | GB_FLAG_ENTITY)) != 0) {
    return;
  }
  k = (flags & GB_FLAG_EMISSIVE) != 0 ? 1.0 : smoothstep(0.5, 0.95, lm.x);
  vec3 r = view_to_world_rel(view_pos_from_depth(taa_unjitter_uv((vec2(q) + 0.5) / res), dep));
  d = length(r);
  y = cameraPosition.y + r.y;
}
#endif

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
#if DIMENSION == -1
    float lava_k = 0.0;
    float y_ref = 31.0;
    float emit_d = t_end;
    dimvol_lava_tap(px, res, lava_k, emit_d, y_ref);
    for (int i = 0; i < DIMVOL_GATHER; i++) {
      float a = (float(i) + jit * DIMVOL_GATHER_JIT) * 2.39996323;
      float rn = (float(i % 4) + 1.0) * 0.25;
      ivec2 q = clamp(px + ivec2(vec2(cos(a), sin(a)) * rn * DIMVOL_GATHER_RADIUS), ivec2(0), ivec2(res) - 1);
      float k;
      float d;
      float y;
      dimvol_lava_tap(q, res, k, d, y);
      k *= (1.0 - rn) * (1.0 - rn) * 1.3;
      if (k > lava_k) {
        lava_k = min(k, 1.0);
        emit_d = d;
        y_ref = y;
      }
    }
#if DEBUG_VIEW == 30
    vec3 v = vec3(lava_k);
#else
    vec3 v = dimvol_march(dir, t_end, jit, lava_k, y_ref, emit_d);
#endif
#else
    vec3 v = dimvol_march(dir, t_end, jit);
#endif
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

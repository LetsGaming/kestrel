#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#define NETHERVOL_MARCH_PASS
#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/post/taa.glsl"
#include "/include/noise.glsl"
#include "/include/post/nether.glsl"

uniform sampler2D colortex10;

layout(location = 0) out vec4 out_vol;

// Nether tier 3. Reduced size target (colortex10, 1/NETHERVOL_DIV per axis) that is also its own history: the buffer is
// not cleared in the Nether, and this pass reads the previous frame of it while it writes the new one (Iris keeps the
// pair). rgb is in-scatter and a is optical depth over NETHERVOL_T0 to NETHERVOL_T1 along the ray of the texel centre.
// Texels whose centre pixel is sky are not marched. The new value is blended into the reprojected history with an
// alpha of 0.10 (0.40 on fast motion, 0.5 off screen), so the per frame jitter averages out even with TAA off.
// Writer: deferred3 (this program). Readers: deferred3 (history) and composite (nethervol_apply).
void main() {
  vec4 res_out = vec4(0.0);
#ifdef NETHERVOL_ACTIVE
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 lp = ivec2(gl_FragCoord.xy);
  ivec2 px = min(lp * NETHERVOL_DIV + NETHERVOL_DIV / 2, ivec2(res) - 1);
  float depth = combined_depth(px);
  vec4 cur = vec4(0.0);
  vec3 dir = vec3(0.0, 0.0, -1.0);
  if (depth < 1.0 && isEyeInWater == 0) {
    vec3 rel = view_to_world_rel(view_pos_from_depth(taa_unjitter_uv((vec2(px) + 0.5) / res), depth));
    dir = normalize(rel);
    cur = nethervol_march(dir, blue(lp, frameCounter), nethervol_heat(px), length(view_pos_from_depth(taa_unjitter_uv((vec2(px) + 0.5) / res), depth)));
  } else {
    dir = normalize(view_to_world_rel(view_pos_from_depth(taa_unjitter_uv((vec2(px) + 0.5) / res), 1.0)));
  }
  ivec2 hs = textureSize(colortex10, 0);
  vec3 pw = dir * 40.0 + (cameraPosition - previousCameraPosition);
  vec4 cp = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(pw, 1.0));
  vec2 uvp = cp.xy / max(cp.w, 0.0001) * 0.5 + 0.5;
  bool valid = cp.w > 0.0001 && all(greaterThan(uvp, vec2(0.0))) && all(lessThan(uvp, vec2(1.0)));
  float alpha = 0.5;
  vec4 hist = cur;
  if (valid) {
    // Motion from the sample pixel, added to the texel's own index: the sample pixel is not the texel centre.
    vec2 pp = vec2(lp) + (uvp - taa_unjitter_uv((vec2(px) + 0.5) / res)) * res / float(NETHERVOL_DIV);
    ivec2 i0 = ivec2(floor(pp));
    vec2 f = pp - vec2(i0);
    vec4 a = texelFetch(colortex10, clamp(i0, ivec2(0), hs - 1), 0);
    vec4 b = texelFetch(colortex10, clamp(i0 + ivec2(1, 0), ivec2(0), hs - 1), 0);
    vec4 c = texelFetch(colortex10, clamp(i0 + ivec2(0, 1), ivec2(0), hs - 1), 0);
    vec4 d = texelFetch(colortex10, clamp(i0 + ivec2(1, 1), ivec2(0), hs - 1), 0);
    hist = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    if (any(isnan(hist)) || any(isinf(hist))) {
      hist = cur;
    }
    float motion = length((uvp - (vec2(px) + 0.5) / res) * res);
    alpha = mix(0.10, 0.40, smoothstep(2.0, 24.0, motion));
    if (frameCounter == 0 || length(cameraPosition - previousCameraPosition) > 24.0) {
      alpha = 1.0;
    }
  }
  vec4 blended = max(mix(hist, cur, alpha), vec4(0.0));
  res_out = vec4(hdr_safe(blended.rgb), blended.a);
#endif
  out_vol = res_out;
}

#endif

#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/post/taa.glsl"
#if CLOUD_DENOISE
// frameCounter is redefined to 0 below when TAA is off, so the cloud jitter reads it through a function made first.
int cloud_frame_index() {
  return frameCounter;
}
#define CLOUD_JITTER_FRAME cloud_frame_index()
#endif
#if !TAA_ENABLED
#define frameCounter 0
#endif
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds.glsl"

layout(location = 0) out vec4 out_cloud;

#if CLOUD_DENOISE && defined(CLOUD_BUFFERED)
uniform sampler2D colortex9;

// Blends the history of colortex9 (kept between frames, read in the same pass that writes it) into the new sample. The
// history is reprojected through the cloud position (a point at 35 percent of the ray inside the slab), so camera
// translation is handled as parallax and clouds keep their history while the player moves, and read with exact
// bilinear weights, so the history never snaps between texels. The weight depends on how far the view turned (shift in
// cloud texels, only a fast turn cuts it) and on camera translation only for clouds nearer than about 500 blocks
// (tcloud is the distance to the slab), plus a loose disocclusion guard, never on how much the two samples differ: the
// jitter noise is exactly that difference. The upsample filters in space, so a weak history still looks smooth. k is
// the weight that was used.
#if CLOUD_QUALITY >= 3
const float CLOUD_HIST_W = 0.8;
#elif CLOUD_QUALITY == 2
const float CLOUD_HIST_W = 0.87;
#else
const float CLOUD_HIST_W = 0.92;
#endif
vec4 cloud_accumulate(vec3 dir, vec4 cur, float tcloud, float tmid, out float k) {
  k = 0.0;
  vec3 pv = mat3(gbufferPreviousModelView) * (dir * tmid + (cameraPosition - previousCameraPosition));
  vec4 pc = gbufferPreviousProjection * vec4(pv, 1.0);
  if (pc.w <= 0.0001) {
    return cur;
  }
  vec2 puv = pc.xy / pc.w * 0.5 + 0.5;
  if (any(lessThan(puv, vec2(0.0))) || any(greaterThan(puv, vec2(1.0)))) {
    return cur;
  }
  ivec2 hs = textureSize(colortex9, 0);
  ivec2 hi = hs - 1;
  vec2 texels = vec2(viewWidth, viewHeight) / CLOUD_BUF_DIV;
  float shift_px = length(puv * texels - gl_FragCoord.xy) * (0.5 * CLOUD_BUF_DIV);
  float moved = length(cameraPosition - previousCameraPosition);
  float turn_k = mix(1.0, 0.55, smoothstep(3.0, 24.0, shift_px)) * (1.0 - smoothstep(24.0, 60.0, shift_px));
  float near_k = 1.0 - smoothstep(300.0, 700.0, tcloud);
  k = CLOUD_HIST_W * turn_k * (1.0 - near_k * smoothstep(1.5, 6.0, moved));
  if (k <= 0.0) {
    return cur;
  }
  // Exact sub texel position (bilinear). A nearest texel read snaps by up to half a texel per frame, which makes the pattern swim.
  vec2 hp = puv * texels - 0.5;
  ivec2 i0 = ivec2(floor(hp));
  vec2 fr = hp - vec2(i0);
  vec4 h = mix(mix(texelFetch(colortex9, clamp(i0, ivec2(0), hi), 0), texelFetch(colortex9, clamp(i0 + ivec2(1, 0), ivec2(0), hi), 0), fr.x),
               mix(texelFetch(colortex9, clamp(i0 + ivec2(0, 1), ivec2(0), hi), 0), texelFetch(colortex9, clamp(i0 + ivec2(1, 1), ivec2(0), hi), 0), fr.x), fr.y);
  if (h.a <= 0.0 && h.r + h.g + h.b <= 0.0) {
    k = 0.0;
    return cur;
  }
  h.a = saturate(h.a);
  float da = abs(h.a - cur.a);
  if (da > 0.9) {
    k *= 1.0 - smoothstep(0.9, 1.0, da);
  }
  return mix(cur, h, k);
}
#endif

// Target colortex9 (reduced size): premultiplied cloud color in rgb and transmittance in a, for the view direction of the
// texel center. The cloud color never depends on depth, so every full size sky pixel can sample it with the weighted
// taps of cloud_half_sample. Tiers 1 and 2 only; tier 0 stays inline in deferred2.
void main() {
  vec4 cl = vec4(0.0, 0.0, 0.0, 1.0);
#ifdef CLOUD_BUFFERED
  vec2 uv = taa_unjitter_uv(gl_FragCoord.xy * CLOUD_BUF_DIV / vec2(viewWidth, viewHeight));
  vec3 rel = view_to_world_rel(view_pos_from_depth(uv, 1.0));
  vec3 dir = rel / max(length(rel), 0.0001);
  float t0;
  float t1;
  float tcloud = 100000.0;
  float tmid = 3000.0;
  if (cloud_span(dir, t0, t1)) {
    tcloud = t0;
    tmid = mix(t0, t1, 0.35);
    vec3 sky = fog_sky(sky_radiance(dir), dir);
    cl = cloud_layer(dir, sky);
  }
#if CLOUD_DEBUG == 5
  cl = vec4(vec3(0.2 * cloud_ign() + 0.0001), 0.0);
#endif
#if CLOUD_DENOISE
  float hist_k;
  cl = cloud_accumulate(dir, vec4(hdr_safe(cl.rgb), cl.a), tcloud, tmid, hist_k);
#if CLOUD_DEBUG == 3
  out_cloud = vec4(vec3(0.2 * hist_k + 0.0001), 0.0);
  return;
#endif
#endif
#endif
  out_cloud = vec4(hdr_safe(cl.rgb), cl.a);
}

#endif

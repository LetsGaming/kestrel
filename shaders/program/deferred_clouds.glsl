#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/post/taa.glsl"
#if CLOUD_DEV_REPROJECT == 1 || CLOUD_DEV_AMORTIZE == 1
#define CLOUD_TEMPORAL 1
#if CLOUD_DEV_AMORTIZE == 0
#define CLOUD_TRACK_DIST 1
#endif
#endif
#if CLOUD_DENOISE
// The cloud jitter reads the real frame counter, also without TAA, because the cloud buffer history averages it.
#define CLOUD_JITTER_FRAME frameCounter
#endif
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds.glsl"

#ifdef CLOUD_TEMPORAL

#include "/program/deferred_clouds_temporal.glsl"

#else

layout(location = 0) out vec4 out_cloud;

#ifdef CLOUD_BUFFERED
uniform sampler2D colortex9;
#include "/include/sky/clouds/texel.glsl"

// Blends the history of colortex9 (kept between frames, read in the same pass that writes it) into the new sample. The
// history is reprojected through the cloud position (a point at 35 percent of the ray inside the slab), so camera
// translation is handled as parallax and clouds keep their history while the player moves, and read with exact
// bilinear weights, so the history never snaps between texels. The weight depends on how far the view turned (shift in
// cloud texels, only a fast turn cuts it) and on camera translation only for clouds nearer than about 500 blocks
// (tcloud is the distance to the slab), plus a loose disocclusion guard, never on how much the two samples differ: the
// jitter noise is exactly that difference. The upsample filters in space, so a weak history still looks smooth. k is
// the weight that was used.
vec4 cloud_accumulate(vec3 dir, vec4 cur, float tcloud, float tmid) {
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
  float k = CLOUD_HIST_W * turn_k * (1.0 - near_k * smoothstep(1.5, 6.0, moved));
  if (k <= 0.0) {
    return cur;
  }
  // Exact sub texel position (bilinear). A nearest texel read snaps by up to half a texel per frame, which makes the pattern swim.
  vec2 hp = puv * texels - 0.5;
  ivec2 i0 = ivec2(floor(hp));
  vec2 fr = hp - vec2(i0);
  vec4 h00 = texelFetch(colortex9, clamp(i0, ivec2(0), hi), 0);
  vec4 h10 = texelFetch(colortex9, clamp(i0 + ivec2(1, 0), ivec2(0), hi), 0);
  vec4 h01 = texelFetch(colortex9, clamp(i0 + ivec2(0, 1), ivec2(0), hi), 0);
  vec4 h11 = texelFetch(colortex9, clamp(i0 + ivec2(1, 1), ivec2(0), hi), 0);
  if (max(max(h00.a, h10.a), max(h01.a, h11.a)) > 0.5 * (1.0 + CLOUD_SKIPPED_A)) {
    return cur;
  }
  vec4 h = mix(mix(h00, h10, fr.x), mix(h01, h11, fr.x), fr.y);
  if (h.a <= 0.0 && h.r + h.g + h.b <= 0.0) {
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
// taps of cloud_half_sample. A texel that no sky pixel can read is not marched (cloud_texel_hidden). Tiers 1 to 3; tier 0
// stays inline in deferred2.
// Writer: deferred1 (this program). Readers: deferred1 (history) and deferred2.
void main() {
  vec4 cl = vec4(0.0, 0.0, 0.0, 1.0);
#ifdef CLOUD_BUFFERED
  vec2 screen_uv = gl_FragCoord.xy * CLOUD_BUF_DIV / vec2(viewWidth, viewHeight);
  CloudRay ray = cloud_texel_ray(screen_uv);
  if (cloud_ray_marches(ray)) {
    if (cloud_texel_hidden(screen_uv, ray.front)) {
      out_cloud = vec4(0.0, 0.0, 0.0, CLOUD_SKIPPED_A);
      return;
    }
    vec3 sky = fog_sky(sky_radiance(ray.dir), ray.dir);
    cl = cloud_layer(ray.dir, sky);
  }
  cl = cloud_accumulate(ray.dir, vec4(hdr_safe(cl.rgb), cl.a), ray.tcloud, ray.tmid);
#endif
  out_cloud = vec4(hdr_safe(cl.rgb), cl.a);
}

#endif

#endif

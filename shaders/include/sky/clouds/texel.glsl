#ifndef INCLUDE_CLOUDS_TEXEL
#define INCLUDE_CLOUDS_TEXEL 1

// One texel of the cloud buffer: its view ray and the test whether any pixel can read it. Used by deferred_clouds.glsl
// and deferred_clouds_march.glsl, inside CLOUD_BUFFERED. Include after sky/clouds.glsl, space.glsl and post/taa.glsl.

uniform sampler2D depthtex2;

// Alpha of a texel that was not marched. It is above every real transmittance, so the history can tell it apart, and a
// sky pixel that still reads it gets clear sky.
const float CLOUD_SKIPPED_A = 1.001;

// History weight at one march per texel and frame.
#if CLOUD_QUALITY >= 3
const float CLOUD_HIST_W = 0.8;
#elif CLOUD_QUALITY == 2
const float CLOUD_HIST_W = 0.87;
#else
const float CLOUD_HIST_W = 0.92;
#endif

// Reach of the visibility test in texels. The 2 by 2 march uses 3, so one test covers the windows of its whole block.
#ifndef CLOUD_HIDE_REACH
#define CLOUD_HIDE_REACH 2
#endif

// deferred2 reads a texel only from pixels at most 2 texels away (cloud_half_sample): sky pixels, and terrain behind the
// entry of the cloud slab. front is the depth of that entry, 1 when only sky can see the texel. One 2 by 2 gather in each
// texel block of that window looks for such a pixel in depthtex2 (no hand, as in deferred2). A gap under 3 px can fall
// between the gathers. uv is the screen position of the texel center.
bool cloud_texel_hidden(vec2 uv, float front) {
  vec2 texel = vec2(CLOUD_BUF_DIV) / vec2(viewWidth, viewHeight);
  for (int j = -CLOUD_HIDE_REACH; j <= CLOUD_HIDE_REACH; j++) {
    for (int i = -CLOUD_HIDE_REACH; i <= CLOUD_HIDE_REACH; i++) {
      if (any(greaterThanEqual(textureGather(depthtex2, uv + vec2(i, j) * texel), vec4(front)))) {
        return false;
      }
    }
  }
  return true;
}

// tcloud is the distance to the slab, tmid the assumed cloud distance, front the depth of the slab entry.
struct CloudRay {
  vec3 dir;
  float tcloud;
  float tmid;
  float front;
  bool spans;
};

CloudRay cloud_texel_ray(vec2 screen_uv) {
  vec2 uv = taa_unjitter_uv(screen_uv);
  vec3 rel = view_to_world_rel(view_pos_from_depth(uv, 1.0));
  CloudRay ray = CloudRay(rel / max(length(rel), 0.0001), 100000.0, 3000.0, 1.0, false);
  float t0;
  float t1;
  ray.spans = cloud_span(ray.dir, t0, t1);
  if (ray.spans) {
    ray.tcloud = t0;
    ray.tmid = mix(t0, t1, 0.35);
  }
  float start;
  float stop;
  if (ray.spans && cloud_terrain_span(ray.dir, start, stop)) {
    vec4 entry = gbufferProjection * vec4(mat3(gbufferModelView) * (ray.dir * start), 1.0);
    ray.front = entry.w > 0.0001 ? clamp(entry.z / entry.w * 0.5 + 0.5, 0.0, 1.0) : 0.0;
  }
  return ray;
}

// The thin layers lie above the main layer, so they show on upward rays that never cross it.
bool cloud_ray_marches(CloudRay ray) {
  return ray.spans || ray.dir.y > 0.06;
}

#ifdef CLOUD_TRACK_DIST
// Marches the ray. aux.x is the opacity weighted cloud distance and aux.y its wind multiple.
vec4 cloud_texel_trace(CloudRay ray, out vec2 aux) {
  vec3 sky = fog_sky(sky_radiance(ray.dir), ray.dir);
  vec4 cl = cloud_layer(ray.dir, sky);
  aux = cloud_layer_dist > 0.0 ? vec2(cloud_layer_dist, cloud_layer_wind) : vec2(ray.tmid, 1.0);
  return vec4(hdr_safe(cl.rgb), cl.a);
}
#endif

#endif

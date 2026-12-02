#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/post/post_uniforms.glsl"
#if SKYMAP_DEV_BACK > 0 || SKYMAP_DEV_IDLE > 0
int skymap_jitter_shift = 0;
int skymap_frame_index() {
  return frameCounter >> skymap_jitter_shift;
}
#else
int skymap_frame_index() {
  return frameCounter;
}
#endif
#define CLOUD_JITTER_FRAME skymap_frame_index()
#define SKYMAP_PASS 1
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds.glsl"
#include "/include/sky/skymap.glsl"
#if SKYMAP_DEV_IDLE > 0 && defined(SKYMAP_ACTIVE)
#include "/include/sky/skymap_seen.glsl"
#endif

layout(location = 0) out vec4 out_map;

// Writes colortex12, the sky direction map read by the water (see skymap.glsl). The size is a fraction of the screen
// (size.buffer.colortex12). Directions are fixed in world space, so the previous frame of the same texel is the history;
// it only loses weight when the camera moves far (the cloud march starts at the camera). The jitter of the cloud march
// changes every frame and the history averages it. Nothing reads the map while the eye is in water, so the pass skips the
// march there and writes alpha 0, which drops the stale history on the first frame above water.
void main() {
#ifdef SKYMAP_ACTIVE
  if (isEyeInWater == 1) {
    out_map = vec4(0.0);
    return;
  }
  ivec2 px = ivec2(gl_FragCoord.xy);
#if SKYMAP_DEV_IDLE > 0
  // Before the early returns, because the counting texel is a corner outside the disc.
  bool no_water = skymap_seen_idle(px);
#endif
  vec4 h = texelFetch(colortex12, px, 0);
  // The map is a disc in a rectangle. Texels beyond the reach of the reader keep their history and are not marched.
  vec2 size = vec2(textureSize(colortex12, 0));
  vec2 disc = (vec2(px) + 0.5) / size * 2.0 - 1.0;
  float reach = skymap_reach(size);
  if (dot(disc, disc) > reach * reach) {
    out_map = h;
    return;
  }
  float k = 0.0;
  if (h.a > 0.5) {
    k = 0.8 * (1.0 - smoothstep(1.0, 8.0, length(cameraPosition - previousCameraPosition)));
  }
  // Spread: bands of 8 rows, one band in four per frame while the camera is still. The updated texels use a lower history
  // weight, so the averaged cloud jitter and the lag stay near a half rate update.
  bool spread = k > 0.4;
#if SKYMAP_DEV_IDLE > 0
  // With no water on screen only a slow refresh runs. A texel without history and a jump of the camera give k = 0 and
  // are marched at once.
  bool slow = no_water && k > 0.0;
  spread = spread || slow;
#endif
  if (spread) {
    int period = 4;
    float keep = 0.75;
#if SKYMAP_DEV_BACK > 0
    if (skymap_behind(disc, -gbufferModelViewInverse[2].xz)) {
      period = SKYMAP_BEHIND_PERIOD;
      keep = 0.5;
      skymap_jitter_shift = SKYMAP_BEHIND_JITTER_SHIFT;
    }
#endif
#if SKYMAP_DEV_IDLE > 0
    if (slow) {
      period = SKYMAP_IDLE_PERIOD;
      keep = 0.5;
      skymap_jitter_shift = SKYMAP_IDLE_JITTER_SHIFT;
    }
#endif
    if ((((px.y >> 3) + frameCounter) & (period - 1)) != 0) {
      out_map = h;
      return;
    }
    k *= keep;
  }
  vec3 dir = skymap_dir((vec2(px) + 0.5) / vec2(textureSize(colortex12, 0)));
  vec3 sky = fog_sky_air(sky_radiance(dir), dir);
  // The map holds no stars. The moon disc still loses the star light that it hides in the sky.
  float moon_cover;
  vec3 disk = sun_moon_light(dir, moon_cover);
  if (moon_cover > 0.0) {
    disk -= sky_stars(dir) * moon_cover;
  }
  vec3 col = sky + max(disk, vec3(0.0));
  col *= min(1.0, 10.0 / max(luma(col), 0.0001));
#ifdef CLOUDS_ACTIVE
  vec4 cl = cloud_layer(dir, sky);
  col = col * cl.a + cl.rgb;
#endif
  out_map = vec4(hdr_safe(mix(hdr_safe(col), hdr_safe(h.rgb), k)), 1.0);
#else
  out_map = vec4(0.0);
#endif
}

#endif

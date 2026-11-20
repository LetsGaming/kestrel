#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/post/post_uniforms.glsl"
int skymap_frame_index() {
  return frameCounter;
}
#define CLOUD_JITTER_FRAME skymap_frame_index()
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds.glsl"
#include "/include/sky/skymap.glsl"

layout(location = 0) out vec4 out_map;

// Writes colortex12, the sky direction map read by the water (see skymap.glsl). The size is a fraction of the screen
// (size.buffer.colortex12). Directions are fixed in world space, so the previous frame of the same texel is the history;
// it only loses weight when the camera moves far (the cloud march starts at the camera). The jitter of the cloud march
// changes every frame and the history averages it.
void main() {
#ifdef SKYMAP_ACTIVE
  ivec2 px = ivec2(gl_FragCoord.xy);
  vec4 h = texelFetch(colortex12, px, 0);
  // UNDERWATER_WINDOW 2 reads this map through the water surface, so it keeps updating under water, with the haze of the air.
  if (isEyeInWater == 1 && UNDERWATER_WINDOW < 2) {
    out_map = h;
    return;
  }
  float k = 0.0;
#if UNDERWATER_WINDOW == 2
  bool h_uw = h.a < 0.97;
  bool hist_ok = h_uw == (isEyeInWater == 1);
#else
  const bool hist_ok = true;
#endif
  if (h.a > 0.5 && hist_ok) {
    k = 0.8 * (1.0 - smoothstep(1.0, 8.0, length(cameraPosition - previousCameraPosition)));
  }
#if SKYMAP_AMORTIZE == 1
  // Spread: bands of 8 rows, one band in four per frame while the camera is still. The updated texels use a lower history
  // weight, so the averaged cloud jitter and the lag stay near the half rate of the Standard path.
  if (k > 0.4) {
    if ((((px.y >> 3) + frameCounter) & 3) != 0) {
      out_map = h;
      return;
    }
    k *= 0.75;
  }
#elif REFLECTIONS < 2
  // Standard: bands of 8 rows update on alternating frames, the other texels keep their history. Skipped while the camera
  // moves fast, where the history weight is low anyway.
  if (k > 0.4 && (((px.y >> 3) + frameCounter) & 1) != 0) {
    out_map = h;
    return;
  }
#endif
  vec3 dir = skymap_dir((vec2(px) + 0.5) / vec2(textureSize(colortex12, 0)));
  vec3 sky = fog_sky_air(sky_radiance(dir), dir);
#if UNDERWATER_WINDOW == 2
  // Under water the window adds the sun and the moon analytically (the zenith texels of this map span about 9 degrees), so
  // the map holds the sky and the clouds only, and its alpha holds the cloud transmittance as 0.55 + 0.4 * T (below 0.97, so a history texel from the other side of the surface is told apart and dropped).
  bool uw = isEyeInWater == 1;
#else
  const bool uw = false;
#endif
  vec3 col = uw ? sky : sky + max(sun_disk(dir) - sky_stars(dir), vec3(0.0));
  col *= min(1.0, 10.0 / max(luma(col), 0.0001));
  float tr = 1.0;
#ifdef CLOUDS_ACTIVE
  vec4 cl = cloud_layer(dir, sky);
  col = col * cl.a + cl.rgb;
  tr = cl.a;
#endif
  float a_new = uw ? 0.55 + 0.4 * saturate(tr) : 1.0;
  out_map = vec4(hdr_safe(mix(hdr_safe(col), hdr_safe(h.rgb), k)), mix(a_new, h.a, k));
#else
  out_map = vec4(0.0);
#endif
}

#endif

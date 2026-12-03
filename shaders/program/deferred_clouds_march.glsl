#include "/settings.glsl"
#include "/include/uniforms.glsl"

// Compute stage of deferred1 with CLOUD_DEV_AMORTIZE (world0/deferred1_a.csh): marches 1 texel of each 2 by 2 block of
// the cloud buffer into colortex15. The fragment stage of deferred1 reconstructs colortex9 from it.
// Writer of colortex15: this program. Reader: deferred1.

layout(local_size_x = 8, local_size_y = 8) in;

#if CLOUD_DEV_AMORTIZE == 1 && CLOUDS_AMOUNT > 0 && CLOUD_QUALITY > 0

// At least one invocation per block of colortex9: half of its size relative to the screen, with a margin that holds at
// any rounding of the dispatch size. Invocations past the last block return at once.
#if CLOUD_QUALITY >= 3
const vec2 workGroupsRender = vec2(0.205, 0.205);
#elif CLOUD_QUALITY == 2
const vec2 workGroupsRender = vec2(0.172, 0.172);
#else
const vec2 workGroupsRender = vec2(0.13, 0.13);
#endif

uniform sampler2D noisetex;
uniform sampler2D colortex9;
layout(rgba16f) uniform writeonly image2D colorimg15;

// The jitter reads the noise at the buffer texel and steps once per march of that texel.
ivec2 cloud_march_texel;
#define CLOUD_JITTER_TEXEL cloud_march_texel
#define CLOUD_JITTER_FRAME (frameCounter / 4)
#define CLOUD_TRACK_DIST 1
#define CLOUD_HIDE_REACH 3

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/post/taa.glsl"
#include "/include/sky/fog.glsl"
#include "/include/sky/clouds.glsl"
#include "/include/sky/clouds/texel.glsl"
#include "/include/sky/clouds/schedule.glsl"

void main() {
  ivec2 size = textureSize(colortex9, 0);
  ivec2 blocks = cloud_block_count(size);
  ivec2 block = ivec2(gl_GlobalInvocationID.xy);
  if (any(greaterThanEqual(block, blocks))) {
    return;
  }
  cloud_march_texel = cloud_marched_texel(block, size, frameCounter);
  vec2 screen_uv = (vec2(cloud_march_texel) + 0.5) * CLOUD_BUF_DIV / vec2(viewWidth, viewHeight);
  CloudRay ray = cloud_texel_ray(screen_uv);
  vec4 cl = vec4(0.0, 0.0, 0.0, 1.0);
  vec2 aux = vec2(ray.tmid, 1.0);
  if (cloud_ray_marches(ray)) {
    if (cloud_texel_hidden(screen_uv, ray.front)) {
      cl.a = CLOUD_SKIPPED_A;
    } else {
      cl = cloud_texel_trace(ray, aux);
    }
  }
  imageStore(colorimg15, block, cl);
  imageStore(colorimg15, block + ivec2(blocks.x, 0), vec4(aux, 0.0, 0.0));
}

#else

const ivec3 workGroups = ivec3(1, 1, 1);

void main() {}

#endif

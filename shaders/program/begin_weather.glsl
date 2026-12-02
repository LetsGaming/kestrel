#include "/settings.glsl"
#include "/include/uniforms.glsl"

// Bakes the weather map images (see sky/clouds/bake.glsl). It runs in the begin stage, so every reader of the same frame
// finds a complete window: a tile whose tag does not match (first frame, camera move, teleport, time wrap, return from
// another dimension) is baked at once, and the other tiles only when their refresh is due.

layout(local_size_x = 8, local_size_y = 8) in;

#if CLOUD_WEATHER_BAKE == 1 && CLOUDS_AMOUNT > 0

#define CLOUD_BAKE_WRITE 1

#include "/include/sky/clouds/weather.glsl"
#include "/include/sky/clouds/bake.glsl"

// One work group per tile of the window (CLOUD_BAKE_TILES per side).
#if CLOUD_WEATHER_TEXEL == 4
#if CLOUD_QUALITY == 0 || CLOUD_QUALITY >= 3
const ivec3 workGroups = ivec3(320, 320, 1);
#else
const ivec3 workGroups = ivec3(256, 256, 1);
#endif
#else
#if CLOUD_QUALITY == 0 || CLOUD_QUALITY >= 3
const ivec3 workGroups = ivec3(160, 160, 1);
#else
const ivec3 workGroups = ivec3(128, 128, 1);
#endif
#endif

layout(rgba16) uniform writeonly image2D cloudwxfine;
layout(rgba16) uniform writeonly image2D cloudwxcoarse;
layout(rgba32i) uniform iimage2D cloudwxtag;

shared int tile_stale;

void store_texel(ivec2 at, vec4 fine, vec4 coarse) {
  imageStore(cloudwxfine, at, fine);
  imageStore(cloudwxcoarse, at, coarse);
}

// The pre threshold values of one view lod: 2 (with the finest octave and its warp) or 1. The coarse value of lod 0 is the
// lod 1 sum without the scatter noise.
void weather_values(vec2 p, float t, int lod, out vec2 a, out float s, out float scatter_add, out float reg, out float n2) {
  vec2 e3;
  vec2 e4;
  float n1;
  float scat;
  cloud_fields_large(p, t, lod > 1, a, reg, n1, n2, e3, e4);
  s = cloud_fields_small(a, reg, n1, n2, e3, e4, lod, scat, scatter_add);
}

void main() {
  ivec2 st = ivec2(gl_WorkGroupID.xy);
  float t = frameTimeCounter;
  ivec2 world = cloud_bake_world_tile(st, cloud_bake_origin(t));
  // One invocation reads the tag, so the whole group takes the same decision before the tag is written again.
  if (gl_LocalInvocationIndex == 0u) {
    tile_stale = cloud_bake_stale(imageLoad(cloudwxtag, st), st, world, t) ? 1 : 0;
  }
  memoryBarrierShared();
  barrier();
  if (tile_stale == 0) {
    return;
  }

  ivec2 local = ivec2(gl_LocalInvocationID.xy);
  vec2 p = (vec2(world * CLOUD_BAKE_TILE + local) + 0.5) * CLOUD_BAKE_TEXEL;
  vec2 a;
  float s;
  float scatter_add;
  float reg;
  float n2;
  weather_values(p, t, 2, a, s, scatter_add, reg, n2);
  vec4 fine = vec4(cloud_bake_enc(s), reg, n2, cloud_type_noise(a));
  weather_values(p, t, 1, a, s, scatter_add, reg, n2);
  vec4 coarse = vec4(cloud_bake_enc(s - scatter_add), reg, n2, cloud_bake_enc(s));

  ivec2 at = st * CLOUD_BAKE_TILE + local;
  store_texel(at, fine, coarse);
  if (at.x == 0) {
    store_texel(ivec2(CLOUD_BAKE_SIZE, at.y), fine, coarse);
  }
  if (at.y == 0) {
    store_texel(ivec2(at.x, CLOUD_BAKE_SIZE), fine, coarse);
  }
  if (at == ivec2(0)) {
    store_texel(ivec2(CLOUD_BAKE_SIZE), fine, coarse);
  }
  if (gl_LocalInvocationIndex == 0u) {
    imageStore(cloudwxtag, st, ivec4(world, CLOUD_BAKE_MAGIC, floatBitsToInt(t)));
  }
}

#else

const ivec3 workGroups = ivec3(1, 1, 1);

void main() {}

#endif

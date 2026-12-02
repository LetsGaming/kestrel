#ifndef INCLUDE_CLOUDS_BAKE
#define INCLUDE_CLOUDS_BAKE 1

// Baked weather map (dev switch CLOUD_WEATHER_BAKE). program/begin_weather.glsl writes the pre threshold values of a window
// around the camera, in wind advected space. Include from weather.glsl only.
//
// Two RGBA16 images of CLOUD_BAKE_SIZE + 1 texels per side, addressed toroidally. Row and column CLOUD_BAKE_SIZE repeat row
// and column 0, because Iris samples a custom image with clamp to edge.
//   fine (lod 2):    s, regional noise, n2, type noise
//   coarse (lod 0):  s without the scatter noise, regional noise, n2, s of lod 1
// The window moves in tiles of CLOUD_BAKE_TILE texels (one compute work group). An RGBA32I image holds one tag per tile:
// world tile x and z, CLOUD_BAKE_MAGIC and the bake time.

// Window width in blocks. It covers CLOUD_RANGE_END plus the longest light tap (tier 0 and tier 3 reach farthest) and the
// cloud shadow map (tools/test/cloud_bake.test.mjs). Mirrored in shaders.properties and the work groups.
#if CLOUD_QUALITY == 0 || CLOUD_QUALITY >= 3
#define CLOUD_BAKE_BLOCKS 10240
#else
#define CLOUD_BAKE_BLOCKS 8192
#endif
const int CLOUD_BAKE_TILE = 8;
const int CLOUD_BAKE_SIZE = CLOUD_BAKE_BLOCKS / CLOUD_WEATHER_TEXEL;
const int CLOUD_BAKE_TILES = CLOUD_BAKE_SIZE / CLOUD_BAKE_TILE;
const float CLOUD_BAKE_TEXEL = float(CLOUD_WEATHER_TEXEL);
// Distance from the camera (per axis) inside which both bilinear texels are always in the window.
const float CLOUD_BAKE_HALF = float((CLOUD_BAKE_TILES / 2 - 1) * CLOUD_BAKE_TILE - 1) * CLOUD_BAKE_TEXEL;
const int CLOUD_BAKE_MAGIC = 0x57EA7;
// Seconds after which a tile is baked again, so the evolution keeps moving (under 1 block of drift in that time).
const float CLOUD_BAKE_REFRESH = 2.0;

// s lies in -0.11 to 1.11.
float cloud_bake_enc(float s) {
  return (s + 0.25) / 1.5;
}

float cloud_bake_dec(float v) {
  return v * 1.5 - 0.25;
}

#ifdef CLOUD_BAKE_WRITE

// First world tile of the window.
ivec2 cloud_bake_origin(float t) {
  vec2 p = cameraPosition.xz + cloud_wind(t);
  return ivec2(floor(p / (float(CLOUD_BAKE_TILE) * CLOUD_BAKE_TEXEL))) - CLOUD_BAKE_TILES / 2;
}

// World tile that the storage tile st holds. The 0.5 keeps an exact multiple from rounding down.
ivec2 cloud_bake_world_tile(ivec2 st, ivec2 origin) {
  return st - CLOUD_BAKE_TILES * ivec2(floor((vec2(st - origin) + 0.5) / float(CLOUD_BAKE_TILES)));
}

// The phase spreads the refresh of the tiles evenly over the period. Equal epochs are less than one period apart.
float cloud_bake_epoch(float t, ivec2 st) {
  return floor(t / CLOUD_BAKE_REFRESH + fract(dot(vec2(st), vec2(0.7548776662, 0.5698402910))));
}

bool cloud_bake_stale(ivec4 tag, ivec2 st, ivec2 world, float t) {
  if (tag.z != CLOUD_BAKE_MAGIC || tag.xy != world) {
    return true;
  }
#if CLOUD_EVOLUTION > 0
  return cloud_bake_epoch(intBitsToFloat(tag.w), st) != cloud_bake_epoch(t, st);
#else
  return false;
#endif
}

#else

uniform sampler2D cloudwxFineTex;
uniform sampler2D cloudwxCoarseTex;

bool cloud_bake_covers(vec2 xz) {
  vec2 d = abs(xz - cameraPosition.xz);
  return max(d.x, d.y) < CLOUD_BAKE_HALF;
}

vec2 cloud_bake_uv(vec2 p) {
  vec2 g = mod(p * (1.0 / CLOUD_BAKE_TEXEL) - 0.5, float(CLOUD_BAKE_SIZE));
  return (g + 0.5) / float(CLOUD_BAKE_SIZE + 1);
}

// cloud_weather_lod_t with the pre threshold values read from the images. Rain, storm and cloudBuild thresholds stay live.
vec4 cloud_weather_baked(vec2 xz, float t, int lod) {
  vec2 uv = cloud_bake_uv(xz + cloud_wind(t));
  CloudState cs = cloud_state();
  float rk = cloud_front_rain(xz, cs);
  vec4 v = lod > 1 ? textureLod(cloudwxFineTex, uv, 0.0) : textureLod(cloudwxCoarseTex, uv, 0.0);
  float s = cloud_bake_dec(lod == 1 ? v.a : v.r);
  float reg = v.g;
  float n2 = v.b;
  float k;
  float c = cloud_cover(s, reg, n2, rk, k);
  float tyr = 0.5;
  if (lod > 0 && c > 0.0) {
    // Lod 1 takes the type noise of the fine map: its 3000 block wavelength hides the 8 block warp difference.
    tyr = lod > 1 ? v.a : textureLod(cloudwxFineTex, uv, 0.0).a;
  }
  float scat = smoothstep(0.45, 0.75, reg);
  return vec4(c, cloud_type(n2, tyr, scat, k, cs), rk, k);
}

#endif

#endif

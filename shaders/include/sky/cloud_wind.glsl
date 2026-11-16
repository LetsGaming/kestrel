#ifndef INCLUDE_CLOUD_WIND
#define INCLUDE_CLOUD_WIND 1

// The cloud drift in blocks per second, shared by the cloud code and the lean of the weather particles. The clouds move
// against this vector. CLOUD_WIND_DIR is its direction rounded for the weather map, CLOUD_WIND_UPWIND the same direction
// at full precision for the particles.
const vec2 CLOUD_WIND_VEC = vec2(3.0, 1.1);
const vec2 CLOUD_WIND_DIR = vec2(0.939, 0.344);
const vec2 CLOUD_WIND_UPWIND = vec2(0.93888, 0.34426);

vec2 cloud_wind(float t) {
  return CLOUD_WIND_VEC * t;
}

#endif

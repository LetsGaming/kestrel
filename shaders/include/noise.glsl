#ifndef INCLUDE_NOISE
#define INCLUDE_NOISE 1

uint hash_u(uint x) {
  x ^= x >> 16u;
  x *= 0x7feb352du;
  x ^= x >> 15u;
  x *= 0x846ca68bu;
  x ^= x >> 16u;
  return x;
}

float hash12(ivec2 p) {
  uint h = hash_u(uint(p.x) * 1973u ^ hash_u(uint(p.y) + 9277u));
  return float(h >> 8) * (1.0 / 16777216.0);
}

float hash13(ivec3 p) {
  uint h = hash_u(uint(p.x) * 1973u ^ hash_u(uint(p.y) * 9277u ^ hash_u(uint(p.z) + 26699u)));
  return float(h >> 8) * (1.0 / 16777216.0);
}

float ign(ivec2 px, int frame) {
  vec2 p = vec2(px) + 5.588238 * float(frame % 64);
  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

#ifdef STAGE_FRAGMENT
float blue(ivec2 px, int frame) {
#if NOISE_BLUE_TEXTURE
  float b = texelFetch(noisetex, px & ivec2(255), 0).r;
#else
  float b = hash12(px & ivec2(255));
#endif
  return fract(b + 0.61803398875 * float(frame % 1024));
}

// Triangular distributed noise in (-1, 1) per channel, each channel built from two of three decorrelated blue samples.
vec3 dither_tpdf(ivec2 px, int frame) {
  float a = blue(px, frame);
  float b = blue(px + ivec2(131, 17), frame);
  float c = blue(px + ivec2(59, 203), frame);
  return vec3(a + b, b + c, c + a) - 1.0;
}
#endif

#endif

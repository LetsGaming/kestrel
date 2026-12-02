#ifndef INCLUDE_WATER_PACKED
#define INCLUDE_WATER_PACKED 1

// Layout of colortex11 (RGBA8, Overworld only).
// rg: 0.5 plus the water wave slope, clamped so that a water texel is never near 0. 0 where there is no water.
// b: weight of the sky reflection part of the water color.
// a: hand mask: the first person arm and held items write 1. The a of water_pack is only the blend weight for rgb:
//    shaders.properties keeps the destination alpha in gbuffers_water.
// Writers: gbuffers_water (water_pack), the hand programs (mask), gbuffers_entities and gbuffers_entities_translucent
// (clear). Glass and ice clear it too, where they cover water. Readers: composite_blend, water/refract.glsl, ssr.glsl,
// composite_bloom, deferred_lighting.

// Lowest r that marks water.
#define WATER_PK_MIN 0.01

vec4 water_pack(vec2 sl, float sky_w) {
  return vec4(clamp(0.5 + sl, vec2(0.02), vec2(0.98)), sky_w, 1.0);
}

vec2 water_unpack_slope(vec2 rg) {
  return rg - 0.5;
}

bool water_px_is_hand(float a) {
  return a > 0.5;
}

#endif

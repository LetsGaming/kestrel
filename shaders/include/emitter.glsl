#ifndef INCLUDE_EMITTER
#define INCLUDE_EMITTER 1

#include "/include/math.glsl"
#include "/include/gbuffer.glsl"

// Block ids come from block.properties (the colored light table; ids above 40, redstone block and wire, get no flags). A pixel of an emitter block gets
// GB_FLAG_EMISSIVE (the lighting pass adds its albedo once) and, for the strong classes, GB_FLAG_EMITTER (an HDR
// boost on top, so the bloom knee is passed). The mask keeps frames, sticks and logs normally lit.
float emitter_mask(vec3 tex_srgb, float lo, float hi) {
  float m = max(luma(tex_srgb), 0.75 * max(tex_srgb.r, max(tex_srgb.g, tex_srgb.b)));
  return smoothstep(lo, hi, m);
}

int block_emitter_flags(int id, vec3 tex_srgb) {
  const int strong = GB_FLAG_EMISSIVE | GB_FLAG_EMITTER;
  if (id < 1 || id > 40) {
    return 0;
  }
  // Whole block glow: glowstone, sea lantern, shroomlight, redstone lamp.
  if (id == 10 || id == 11 || id == 12 || id == 14) {
    return strong;
  }
  // Bright but softer: froglights and lava keep their own color without the boost.
  if (id == 22 || id == 23 || id == 24 || id == 9) {
    return GB_FLAG_EMISSIVE;
  }
  // Only the lit face: jack o lantern and lit furnaces.
  if (id == 13 || id == 34) {
    return emitter_mask(tex_srgb, 0.62, 0.82) > 0.5 ? strong : 0;
  }
  // Copper frames reach 0.57 on this measure and the green flame starts at 0.61, so the threshold sits between them.
  if (id >= 36 && id <= 40) {
    return emitter_mask(tex_srgb, 0.50, 0.68) > 0.5 ? strong : 0;
  }
  // Glass, flame and crystal texels of the other emitters.
  bool masked = (id >= 1 && id <= 8) || (id >= 15 && id <= 19) || id == 21 || (id >= 25 && id <= 28) || id == 33;
  if (masked && emitter_mask(tex_srgb, 0.40, 0.60) > 0.5) {
    return strong;
  }
  return 0;
}

#endif

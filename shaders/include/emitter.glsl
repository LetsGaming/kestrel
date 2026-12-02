#ifndef INCLUDE_EMITTER
#define INCLUDE_EMITTER 1

#include "/include/math.glsl"
#include "/include/gbuffer.glsl"
#include "/include/block_ids.glsl"

// Block ids come from block.properties (the colored light table; ids above copper lantern, redstone block and wire, get no flags). A pixel of an emitter block gets
// GB_FLAG_EMISSIVE (the lighting pass adds its albedo once) and, for the strong classes, GB_FLAG_EMITTER (an HDR
// boost on top, so the bloom knee is passed). The mask keeps frames, sticks and logs normally lit.
float emitter_mask(vec3 tex_srgb, float lo, float hi) {
  float m = max(luma(tex_srgb), 0.75 * max(tex_srgb.r, max(tex_srgb.g, tex_srgb.b)));
  return smoothstep(lo, hi, m);
}

int block_emitter_flags(int id, vec3 tex_srgb) {
  const int strong = GB_FLAG_EMISSIVE | GB_FLAG_EMITTER;
  if (id < BLOCK_ID_TORCH || id > BLOCK_ID_OXIDIZED_COPPER_LANTERN) {
    return 0;
  }
  // Whole block glow: glowstone, sea lantern, shroomlight, redstone lamp.
  if (id == BLOCK_ID_GLOWSTONE || id == BLOCK_ID_SEA_LANTERN || id == BLOCK_ID_SHROOMLIGHT || id == BLOCK_ID_REDSTONE_LAMP) {
    return strong;
  }
  // Bright but softer: froglights and lava keep their own color without the boost.
  if (id == BLOCK_ID_OCHRE_FROGLIGHT || id == BLOCK_ID_VERDANT_FROGLIGHT || id == BLOCK_ID_PEARLESCENT_FROGLIGHT || id == BLOCK_ID_LAVA) {
    return GB_FLAG_EMISSIVE;
  }
  // Only the lit face: jack o lantern and lit furnaces.
  if (id == BLOCK_ID_JACK_O_LANTERN || id == BLOCK_ID_LIT_FURNACE) {
    return emitter_mask(tex_srgb, 0.62, 0.82) > 0.5 ? strong : 0;
  }
  // Copper frames reach 0.57 on this measure and the green flame starts at 0.61, so the threshold sits between them.
  if (id >= BLOCK_ID_COPPER_TORCH && id <= BLOCK_ID_OXIDIZED_COPPER_LANTERN) {
    return emitter_mask(tex_srgb, 0.50, 0.68) > 0.5 ? strong : 0;
  }
  // Glass, flame and crystal texels of the other emitters: torches to soul fire, copper bulbs and candles, end rod, beacon to
  // respawn anchor, redstone torch.
  bool masked = (id >= BLOCK_ID_TORCH && id <= BLOCK_ID_SOUL_FIRE) || (id >= BLOCK_ID_COPPER_BULB && id <= BLOCK_ID_CANDLE) || id == BLOCK_ID_END_ROD || (id >= BLOCK_ID_BEACON && id <= BLOCK_ID_RESPAWN_ANCHOR) || id == BLOCK_ID_REDSTONE_TORCH;
  if (masked && emitter_mask(tex_srgb, 0.40, 0.60) > 0.5) {
    return strong;
  }
  return 0;
}

#endif

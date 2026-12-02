#ifndef INCLUDE_ENTITY
#define INCLUDE_ENTITY 1

#include "/include/math.glsl"
#include "/include/gbuffer.glsl"
#include "/include/block_ids.glsl"

// Ids come from entity.properties (entityId) and block.properties (blockEntityId).
#define ENTITY_ID_EMISSIVE 1
#define ENTITY_ID_GLOW 2
#define BLOCK_ENTITY_ID_PORTAL BLOCK_ID_END_PORTAL
#define BLOCK_ENTITY_ID_CONDUIT BLOCK_ID_CONDUIT

// Glow classes light only the bright texels, so the dark parts of the model keep normal lighting.
int entity_emissive_flags(int id, vec3 tex_srgb) {
  if (id == ENTITY_ID_EMISSIVE) {
    return GB_FLAG_EMISSIVE;
  }
  if (id == ENTITY_ID_GLOW && luma(tex_srgb) > 0.6) {
    return GB_FLAG_EMISSIVE;
  }
  return 0;
}

#if defined(STAGE_FRAGMENT) && !defined(PASS_SCREEN)
uniform ivec2 eyeBrightnessSmooth;

// The vertex light of a model near the camera can be zero (the player model in third person). Such a model uses the light
// at the player's eye, so it never renders without any light.
vec2 entity_light_fallback(vec2 lm, float dist) {
  if (lm.x + lm.y < 0.01 && dist < 8.0) {
    return max(lm, vec2(eyeBrightnessSmooth) / 240.0);
  }
  return lm;
}
#endif

int block_entity_emissive_flags(int id, vec3 tex_srgb) {
  if (id == BLOCK_ENTITY_ID_PORTAL) {
    return GB_FLAG_EMISSIVE;
  }
  if (id == BLOCK_ENTITY_ID_CONDUIT && luma(tex_srgb) > 0.6) {
    return GB_FLAG_EMISSIVE;
  }
  return 0;
}

#endif

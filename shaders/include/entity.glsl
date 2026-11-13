#ifndef INCLUDE_ENTITY
#define INCLUDE_ENTITY 1

#include "/include/math.glsl"
#include "/include/gbuffer.glsl"

// Ids come from entity.properties (entityId) and block.properties (blockEntityId).
#define ENTITY_ID_EMISSIVE 1
#define ENTITY_ID_GLOW 2
#define BLOCK_ENTITY_ID_PORTAL 140
#define BLOCK_ENTITY_ID_CONDUIT 30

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

#ifndef INCLUDE_GBUFFER
#define INCLUDE_GBUFFER 1

#include "/include/math.glsl"
#include "/include/block_ids.glsl"

#define GB_FLAG_ENTITY 1
#define GB_FLAG_HAND 2
#define GB_FLAG_EMISSIVE 4
// Leaves, grass and other plants (block ids 101 to 113 in block.properties). AO treats them as weak receivers and weak occluders.
#define GB_FLAG_FOLIAGE 8
#define BLOCK_ID_FOLIAGE_MIN BLOCK_ID_LEAVES
#define BLOCK_ID_FOLIAGE_MAX BLOCK_ID_STILL_PLANT
#define GB_FLAG_LOD 16
#define GB_FLAG_METAL 64
#define GB_FLAG_EMITTER 128
// Shader local, never stored: light_surface skips the shadow map and cloud shadow lookups (the water body at REFLECTIONS below 2).
#define GB_FLAG_NO_SHADOW 256

vec2 oct_encode(vec3 n) {
  n /= (abs(n.x) + abs(n.y) + abs(n.z));
  vec2 e = n.xy;
  if (n.z < 0.0) {
    e = (1.0 - abs(e.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
  }
  return e;
}

vec3 oct_decode(vec2 e) {
  vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
  if (n.z < 0.0) {
    n.xy = (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
  }
  return normalize(n);
}

// colortex1 RGBA8: normal octahedral x, y; block light; sky light.
// colortex2 RGBA8: albedo rgb as sampled (sRGB encoded); alpha holds the flag bits.
// Vanilla ambient occlusion stays baked into the vertex color; ao is in the signatures, is not stored and decodes as 1.
// COMPAT_LABPBR 1: block and sky light use 6 bits each and the low 2 bits of both bytes carry material (0 to 15, the
// labPBR smoothness). Off: material is not stored and the light values keep all 8 bits.
void encode_gbuffer(vec3 n_world, vec2 lm, vec3 albedo, float ao, int material, int flags,
                    out vec4 c1, out vec4 c2) {
  vec2 o = oct_encode(safe_normalize(n_world, vec3(0.0, 1.0, 0.0))) * 0.5 + 0.5;
#if COMPAT_LABPBR
  int mat = clamp(material, 0, 15);
  ivec2 q = ivec2(clamp(lm, 0.0, 1.0) * 63.0 + 0.5);
  c1 = vec4(o, float(q.x * 4 + (mat & 3)) / 255.0, float(q.y * 4 + ((mat >> 2) & 3)) / 255.0);
#else
  c1 = vec4(o, clamp(lm, 0.0, 1.0));
#endif
  c2 = vec4(albedo, float(flags & 255) / 255.0);
}

vec3 gb_normal(vec4 c1) {
  return oct_decode(c1.xy * 2.0 - 1.0);
}

// Flag bits from the alpha of colortex2.
int gb_flags(float a) {
  return int(a * 255.0 + 0.5);
}

void decode_gbuffer(vec4 c1, vec4 c2, out vec3 n_world, out vec2 lm, out vec3 albedo, out float ao,
                    out int material, out int flags) {
  n_world = gb_normal(c1);
#if COMPAT_LABPBR
  ivec2 v = ivec2(c1.zw * 255.0 + 0.5);
  lm = vec2(float(v.x >> 2), float(v.y >> 2)) / 63.0;
  material = (v.x & 3) | ((v.y & 3) << 2);
#else
  lm = c1.zw;
  material = 0;
#endif
  albedo = c2.rgb;
  ao = 1.0;
  flags = gb_flags(c2.a);
}

// Voxy face index: axis 0 y, 1 z, 2 x in face >> 1; bit 0 set means the positive direction.
vec3 lod_face_normal(uint face) {
  uint axis = face >> 1u;
  float s = (face & 1u) != 0u ? 1.0 : -1.0;
  if (axis == 0u) {
    return vec3(0.0, s, 0.0);
  }
  if (axis == 1u) {
    return vec3(0.0, 0.0, s);
  }
  return vec3(s, 0.0, 0.0);
}

#endif

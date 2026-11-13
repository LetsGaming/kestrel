#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/lighting/shadow.glsl"
#include "/include/lighting/lightfield.glsl"

#ifdef STAGE_VERTEX

in vec3 vaPosition;
#ifdef SHADOW_ALPHA_TEST
in vec2 vaUV0;
out vec2 v_uv;
#endif

#ifdef LF_ACTIVE
in vec4 mc_Entity;
in vec4 at_midBlock;
in vec3 vaNormal;
layout(r8ui) uniform writeonly uimage3D lightvoxel;

void lf_voxelize(vec3 rel) {
  vec3 m = at_midBlock.xyz / 64.0;
  if (dot(m, m) < 0.000001) {
    return;
  }
  float s = dot(m, vaNormal);
  vec3 center = s > 0.0 ? rel - m : rel + m;
  int id = int(mc_Entity.x + 0.5);
  uint code = 0u;
  if (id >= 1 && id <= LF_TABLE_COUNT) {
    code = uint(id);
  }
#ifdef LF_GENERIC_EMITTERS
  else if (at_midBlock.w > 1.5 && at_midBlock.w < 15.5) {
    code = LF_VOXEL_GENERIC + uint(at_midBlock.w + 0.5);
  }
#endif
#ifdef LF_SOLID_WRITE
  else if (abs(s) > 0.45) {
    code = LF_VOXEL_OPAQUE;
  }
#endif
  if (code == 0u) {
    return;
  }
  vec3 cam = floor(cameraPosition);
  ivec3 cf = ivec3(cam);
  ivec3 cell = ivec3(floor(center + (cameraPosition - cam))) + cf;
  ivec3 w = cell - (cf - LF_HALF);
  if (any(lessThan(w, ivec3(0))) || any(greaterThanEqual(w, LF_SIZE))) {
    return;
  }
  imageStore(lightvoxel, cell & LF_MASK, uvec4(code, 0u, 0u, 0u));
}
#endif

void main() {
#ifdef LF_ACTIVE
  lf_voxelize(vaPosition + chunkOffset);
#endif
  vec4 p = projectionMatrix * modelViewMatrix * vec4(vaPosition + chunkOffset, 1.0);
  p.xy = shadow_distort(p.xy);
  gl_Position = p;
#ifdef SHADOW_ALPHA_TEST
  v_uv = vaUV0;
#endif
}

#else

#ifdef SHADOW_ALPHA_TEST
uniform sampler2D gtexture;
in vec2 v_uv;

void main() {
  if (texture(gtexture, v_uv).a < 0.1) {
    discard;
  }
}
#else
void main() {
}
#endif

#endif

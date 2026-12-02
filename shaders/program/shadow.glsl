#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/lighting/shadow.glsl"
#include "/include/lighting/lightfield.glsl"

#ifdef STAGE_VERTEX

#if defined(LF_ACTIVE) && defined(LF_SOLID_WRITE)
#define LF_FACE_TEST 1
// A full face is about square on the atlas. The sides of snow layers and soul sand pass, the sides of slabs do not.
#define LF_FACE_MIN_ASPECT 0.8
uniform sampler2D gtexture;
#endif

in vec3 vaPosition;
#if defined(SHADOW_ALPHA_TEST) || FOLIAGE_WAVING > 0 || defined(LF_FACE_TEST)
in vec2 vaUV0;
#endif
#ifdef SHADOW_ALPHA_TEST
out vec2 v_uv;
#endif
#if defined(LF_ACTIVE) || FOLIAGE_WAVING > 0
in vec4 mc_Entity;
in vec3 vaNormal;
#endif
#if FOLIAGE_WAVING > 0 || defined(LF_FACE_TEST)
in vec4 mc_midTexCoord;
#endif
#if FOLIAGE_WAVING > 0
#include "/include/foliage_wind.glsl"
#endif

#ifdef LF_ACTIVE
in vec4 at_midBlock;
layout(r8ui) uniform writeonly uimage3D lightvoxel;

void lf_voxelize(vec3 rel) {
  // Conservative reject before the center math: most shadow vertices lie far outside the voxel volume.
  if (dot(rel, rel) > float((COLORED_LIGHT_DISTANCE + 5) * (COLORED_LIGHT_DISTANCE + 5))) {
    return;
  }
  vec3 m = at_midBlock.xyz / 64.0;
  if (dot(m, m) < 0.000001) {
    return;
  }
  // at_midBlock points from the vertex to the block center.
  vec3 center = rel + m;
  vec3 frac_cam = cameraPosition - floor(cameraPosition);
  int id = int(mc_Entity.x + 0.5);
  uint code = 0u;
  if (id >= 1 && id <= LF_VOXEL_MAX) {
    code = uint(id);
  }
#ifdef LF_SOLID_WRITE
  else {
    vec3 d = -m;
    // One store per quad: only the corner at both negative tangential edges of the block writes, so a narrow face such as a
    // fence post top never does.
    vec3 tang = vec3(1.0) - step(vec3(0.5), abs(vaNormal));
    if (dot(d, vaNormal) > 0.45 && all(lessThan(d * tang - (vec3(1.0) - tang), vec3(-0.45)))) {
      vec2 half_size = abs(vaUV0 - mc_midTexCoord.xy) * vec2(textureSize(gtexture, 0));
      if (min(half_size.x, half_size.y) >= LF_FACE_MIN_ASPECT * max(half_size.x, half_size.y)) {
        code = LF_VOXEL_OPAQUE;
      }
    }
  }
#endif
  if (code == 0u) {
    return;
  }
  vec3 cam = floor(cameraPosition);
  ivec3 cf = ivec3(cam);
  ivec3 cell = ivec3(floor(center + frac_cam)) + cf;
  ivec3 w = cell - lf_origin(cf);
  if (lf_outside(w)) {
    return;
  }
  vec3 from_cam = vec3(w - LF_HALF) + 0.5;
  if (dot(from_cam, from_cam) > float((COLORED_LIGHT_DISTANCE + 2) * (COLORED_LIGHT_DISTANCE + 2))) {
    return;
  }
  imageStore(lightvoxel, lf_index(cell), uvec4(code, 0u, 0u, 0u));
}
#endif

void main() {
#ifdef LF_ACTIVE
  lf_voxelize(vaPosition + chunkOffset);
#endif
  vec3 pos = vaPosition + chunkOffset;
#if FOLIAGE_WAVING > 0
  pos += foliage_wind(pos, mc_Entity.x, vaUV0.y < mc_midTexCoord.y ? 1.0 : 0.0, vaNormal);
#endif
  vec4 p = projectionMatrix * modelViewMatrix * vec4(pos, 1.0);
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

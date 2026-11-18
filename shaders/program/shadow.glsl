#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/lighting/shadow.glsl"
#include "/include/lighting/lightfield.glsl"

#ifdef STAGE_VERTEX

in vec3 vaPosition;
#if defined(SHADOW_ALPHA_TEST) || FOLIAGE_WAVING > 0
in vec2 vaUV0;
#endif
#ifdef SHADOW_ALPHA_TEST
out vec2 v_uv;
#endif
#if defined(LF_ACTIVE) || FOLIAGE_WAVING > 0
in vec4 mc_Entity;
in vec3 vaNormal;
#endif
#if FOLIAGE_WAVING > 0
in vec4 mc_midTexCoord;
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
  // The sign of at_midBlock is unknown. A block center is always at a half integer world position, so the candidate that
  // lies on one decides. Partial blocks (wall torches) sit off center and are decided here; full block corners are
  // ambiguous and fall back to the outward normal test.
  vec3 frac_cam = cameraPosition - floor(cameraPosition);
  vec3 c1 = rel - m;
  vec3 c2 = rel + m;
  vec3 f1 = abs(fract(c1 + frac_cam) - 0.5);
  vec3 f2 = abs(fract(c2 + frac_cam) - 0.5);
  float e1 = f1.x + f1.y + f1.z;
  float e2 = f2.x + f2.y + f2.z;
  vec3 center;
  if (abs(e1 - e2) > 0.03) {
    center = e1 < e2 ? c1 : c2;
  } else {
    center = dot(m, vaNormal) > 0.0 ? c1 : c2;
  }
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
  else {
    vec3 d = rel - center;
    // One store per quad: only the corner with negative tangential offsets writes.
    vec3 tang = vec3(1.0) - step(vec3(0.5), abs(vaNormal));
    if (dot(d, vaNormal) > 0.45 && all(lessThan(d * tang, vec3(0.01)))) {
      code = LF_VOXEL_OPAQUE;
    }
  }
#endif
  if (code == 0u) {
    return;
  }
  vec3 cam = floor(cameraPosition);
  ivec3 cf = ivec3(cam);
  ivec3 cell = ivec3(floor(center + frac_cam)) + cf;
  ivec3 w = cell - (cf - LF_HALF);
  if (any(lessThan(w, ivec3(0))) || any(greaterThanEqual(w, LF_SIZE))) {
    return;
  }
  vec3 from_cam = vec3(w - LF_HALF) + 0.5;
  if (dot(from_cam, from_cam) > float((COLORED_LIGHT_DISTANCE + 2) * (COLORED_LIGHT_DISTANCE + 2))) {
    return;
  }
  imageStore(lightvoxel, cell & LF_MASK, uvec4(code, 0u, 0u, 0u));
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

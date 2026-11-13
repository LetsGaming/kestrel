#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/lighting/lightfield.glsl"
#include "/include/lighting/lightshadow.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;

#ifdef LS_ACTIVE

layout(rgba8) uniform readonly image3D lightfield;
layout(r8ui) uniform readonly uimage3D lightvoxel;
layout(rgba8) uniform writeonly image3D lightvis;

ivec3 ls_origin;

bool ls_outside(ivec3 w) {
  return any(lessThan(w, ivec3(0))) || any(greaterThanEqual(w, LF_SIZE));
}

bool ls_opaque(ivec3 w) {
  return imageLoad(lightvoxel, (ls_origin + w) & LF_MASK).r == LF_VOXEL_OPAQUE;
}

float ls_level(ivec3 w, float own) {
  if (ls_outside(w)) {
    return own;
  }
  float a = imageLoad(lightfield, (ls_origin + w) & LF_MASK).a;
  return a > 0.0 ? a : own;
}

void main() {
  ivec3 g = ivec3(gl_GlobalInvocationID);
  ivec3 cf = ivec3(floor(cameraPosition));
  int parity = frameCounter & 1;
  int sx = (parity + cf.x + cf.y + cf.z + g.y + g.z) & 1;
  ivec3 w = ivec3(2 * g.x + sx, g.y, g.z);
  ls_origin = cf - LF_HALF;
  ivec3 idx = (ls_origin + w) & LF_MASK;

  if (ls_opaque(w)) {
    imageStore(lightvis, idx, vec4(0.5, 0.5, 0.5, 0.0));
    return;
  }
  float own = imageLoad(lightfield, idx).a;
  if (own <= 0.0) {
    imageStore(lightvis, idx, vec4(0.5, 0.5, 0.5, 1.0));
    return;
  }

  vec3 grad = vec3(
    ls_level(w + ivec3(1, 0, 0), own) - ls_level(w - ivec3(1, 0, 0), own),
    ls_level(w + ivec3(0, 1, 0), own) - ls_level(w - ivec3(0, 1, 0), own),
    ls_level(w + ivec3(0, 0, 1), own) - ls_level(w - ivec3(0, 0, 1), own));
  float glen = length(grad);
  float dec = floor(255.0 / float(COLORED_LIGHT_RANGE) + 0.5) / 255.0;
  float conf = clamp(glen / (1.5 * dec), 0.0, 1.0);
  vec3 dir = glen > 0.0001 ? grad / glen : vec3(0.0);

  float hits = 0.0;
  if (conf > 0.0) {
    for (int i = 1; i <= LS_STEPS; i++) {
      ivec3 c = ivec3(floor(vec3(w) + 0.5 + dir * float(i)));
      if (ls_outside(c)) {
        break;
      }
      if (ls_opaque(c)) {
        hits += 1.0;
      }
    }
  }
  float vis = 1.0 - LS_SHADOW_DEPTH * clamp((hits - 0.5) * 0.5, 0.0, 1.0) * conf;

  int cnt = 0;
  for (int dz = -1; dz <= 1; dz++) {
    for (int dy = -1; dy <= 1; dy++) {
      for (int dx = -1; dx <= 1; dx++) {
        ivec3 c = w + ivec3(dx, dy, dz);
        if ((dx != 0 || dy != 0 || dz != 0) && !ls_outside(c) && ls_opaque(c)) {
          cnt++;
        }
      }
    }
  }
  float occ = clamp((float(cnt) - 9.0) / 10.0, 0.0, 1.0);
  float factor = max(vis * (1.0 - LS_CONTACT * occ), 0.04);
  imageStore(lightvis, idx, vec4(dir * conf * 0.5 + 0.5, factor));
}

#else

void main() {
}

#endif

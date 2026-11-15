#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/lighting/lightfield.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;

#ifdef LF_ACTIVE

layout(rgba8) uniform image3D lightfield;
layout(r8ui) uniform readonly uimage3D lightvoxel;

#define LF_HOLD_DROP (2.0 / 255.0)

const ivec3 LF_DIRS[6] = ivec3[6](ivec3(1, 0, 0), ivec3(-1, 0, 0), ivec3(0, 1, 0), ivec3(0, -1, 0),
                                  ivec3(0, 0, 1), ivec3(0, 0, -1));

void main() {
#if LF_PHASE == 1 && COLORED_LIGHT_QUALITY == 0
  return;
#else
  ivec3 g = ivec3(gl_GlobalInvocationID);
  ivec3 cf = ivec3(floor(cameraPosition));
  int parity = (frameCounter + LF_PHASE) & 1;
  int sx = (parity + cf.x + cf.y + cf.z + g.y + g.z) & 1;
  ivec3 w = ivec3(2 * g.x + sx, g.y, g.z);
  ivec3 origin = cf - LF_HALF;
  ivec3 idx = (origin + w) & LF_MASK;
  vec3 from_cam = vec3(w - LF_HALF);
  if (dot(from_cam, from_cam) > float(COLORED_LIGHT_DISTANCE * COLORED_LIGHT_DISTANCE)) {
    imageStore(lightfield, idx, vec4(0.0));
    return;
  }

#ifdef LF_TEST
  imageStore(lightfield, idx, vec4(float(w.x & 15) / 15.0, float(w.z & 15) / 15.0, float(w.y & 15) / 15.0, 1.0));
  return;
#endif
  uint code = imageLoad(lightvoxel, idx).r;
  if (code == LF_VOXEL_OPAQUE) {
    imageStore(lightfield, idx, vec4(0.0));
    return;
  }

  vec3 hue0 = LF_WARM;
  float lvl0 = 0.0;
  if (code != 0u) {
    lf_emitter(code, hue0, lvl0);
  }
  float dec = floor(255.0 / float(COLORED_LIGHT_RANGE) + 0.5) / 255.0;
  vec4 own_prev = code == 0u ? imageLoad(lightfield, idx) : vec4(0.0);
  float nb_raw_max = 0.0;

  vec3 cand_hue[7];
  float cand_lvl[7];
  cand_hue[6] = hue0;
  cand_lvl[6] = lvl0;
  float lmax = lvl0;
  for (int i = 0; i < 6; i++) {
    cand_hue[i] = vec3(0.0);
    cand_lvl[i] = 0.0;
    ivec3 nw = w + LF_DIRS[i];
    if (any(lessThan(nw, ivec3(0))) || any(greaterThanEqual(nw, LF_SIZE))) {
      continue;
    }
    vec4 s = imageLoad(lightfield, (origin + nw) & LF_MASK);
    nb_raw_max = max(nb_raw_max, s.a);
    float l = s.a - dec;
    if (l > 0.0) {
      cand_hue[i] = s.rgb;
      cand_lvl[i] = l;
      lmax = max(lmax, l);
    }
  }

  // An emitter that vanishes from the voxel image for a few frames (the shadow pass skipped its chunk) fades out slowly
  // instead of dropping at once. A strict local maximum of the field can only be a source.
  if (code == 0u && own_prev.a > nb_raw_max + 0.5 * dec) {
    float held = own_prev.a - LF_HOLD_DROP;
    if (held > 0.0) {
      cand_hue[6] = own_prev.rgb;
      cand_lvl[6] = held;
      lmax = max(lmax, held);
    }
  }

  if (lmax <= 0.0) {
    imageStore(lightfield, idx, vec4(0.0));
    return;
  }
  vec3 hsum = vec3(0.0);
  float wsum = 0.0;
  for (int i = 0; i < 7; i++) {
    if (cand_lvl[i] > 0.0) {
      float wt = exp(LF_BLEND_SHARPNESS * (cand_lvl[i] - lmax));
      hsum += cand_hue[i] * wt;
      wsum += wt;
    }
  }
  vec3 hue = hsum / wsum;
  hue /= max(max(hue.r, hue.g), max(hue.b, 0.0001));
  imageStore(lightfield, idx, vec4(hue, lmax));
#endif
}

#else

void main() {
}

#endif

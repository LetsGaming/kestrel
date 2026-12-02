#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/lighting/lightfield.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;

#ifdef LF_ACTIVE

layout(rgba8) uniform image3D lightfield;
layout(r8ui) uniform readonly uimage3D lightvoxel;

// Fade of a vanished emitter in image levels (1/255) per second: an update drops the share of one frame time, 2 levels at 60 fps.
#define LF_HOLD_RATE 120.0

uniform float frameTime;

const ivec3 LF_DIRS[6] = ivec3[6](ivec3(1, 0, 0), ivec3(-1, 0, 0), ivec3(0, 1, 0), ivec3(0, -1, 0),
                                  ivec3(0, 0, 1), ivec3(0, 0, -1));

void main() {
#if LF_PHASE == 1 && !defined(LF_PHASE1_ACTIVE)
  return;
#else
  ivec3 g = ivec3(gl_GlobalInvocationID);
  ivec3 cf = ivec3(floor(cameraPosition));
  int parity = (frameCounter + LF_PHASE) & 1;
  int sx = (parity + cf.x + cf.y + cf.z + g.y + g.z) & 1;
  ivec3 w = ivec3(2 * g.x + sx, g.y, g.z);
  ivec3 origin = lf_origin(cf);
  ivec3 idx = lf_index(origin + w);
  vec3 from_cam = vec3(w - LF_HALF);
  // The top and bottom layers hold the cells that just wrapped in from the other side of the window, so they stay empty.
  if (dot(from_cam, from_cam) > float(COLORED_LIGHT_DISTANCE * COLORED_LIGHT_DISTANCE) || w.y == 0 || w.y == LF_SIZE.y - 1) {
    imageStore(lightfield, idx, vec4(0.0));
    return;
  }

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
    if (lf_outside(nw)) {
      continue;
    }
    vec4 s = imageLoad(lightfield, lf_index(origin + nw));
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
    // The image holds whole levels only, so the fraction of the step counts as one more level on that share of the updates.
    float drop = floor(LF_HOLD_RATE * frameTime + fract(float(frameCounter % 1024) * 0.61803398875)) / 255.0;
    float held = own_prev.a - drop;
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

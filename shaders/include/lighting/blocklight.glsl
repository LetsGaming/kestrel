#ifndef INCLUDE_BLOCKLIGHT
#define INCLUDE_BLOCKLIGHT 1

#include "/include/gbuffer.glsl"
#include "/include/lighting/lightfield.glsl"
#include "/include/lighting/lightshadow.glsl"

#if HELD_LIGHT && defined(STAGE_FRAGMENT) && !defined(LOD_PATH)
#define LF_HAND_LIGHT 1
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;
uniform int heldItemId;
uniform int heldItemId2;
uniform vec3 eyePosition;
#endif

#if defined(LF_ACTIVE) && defined(STAGE_FRAGMENT) && !defined(LOD_PATH)
#define LF_SAMPLE 1
uniform sampler3D lightfieldTex;
#endif

// Our block light curve: vanilla light level as a fraction (lm = level / 15), a smooth power law that reaches zero
// at the last block of the vanilla reach.
float block_light_curve(float t) {
  return pow(clamp(t, 0.0, 1.0), 2.4) * 1.6 * LIGHT_BLOCK_INTENSITY;
}

#define LF_DARK_SKY 0.5

float lf_curve(float t) {
  return pow(clamp(t, 0.0, 1.0), LF_CURVE_EXP) * LF_CURVE_GAIN * LIGHT_BLOCK_INTENSITY;
}

float lf_luma(vec3 c) {
  return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Saturation capped hue with the luminance of the warm default so colors do not change brightness.
vec3 lf_tint(vec3 hue) {
  vec3 c = max(mix(vec3(1.0), hue, COLORED_LIGHT_SATURATION), vec3(0.0));
  float lum_match = clamp(lf_luma(LF_WARM) / max(lf_luma(c), 0.05), 0.7, 1.4);
  return c * mix(1.0, lum_match, 0.35);
}

// Warm default light, no hue field. Used by LOD pixels, other dimensions and when colored light is off.
vec3 block_light(float lm_block, vec3 n_world) {
  return LF_WARM * block_light_curve(lm_block);
}

#ifdef LF_SAMPLE
// Returns the hue field blend weight (0 means warm default) and the saturated tint.
float lf_sample(vec3 rel, vec3 n, out vec3 tint, out float lvl) {
  vec3 cam = floor(cameraPosition);
  vec3 p = rel + (cameraPosition - cam) + n * 0.55;
  float t = clamp((length(p) / float(COLORED_LIGHT_DISTANCE) - 0.6) / 0.4, 0.0, 1.0);
  float fade = 1.0 - t * t * (3.0 - 2.0 * t);
  tint = LF_WARM;
  lvl = 0.0;
  if (fade <= 0.0) {
    return 0.0;
  }
  vec3 g = p - 0.5;
  vec3 i0f = floor(g);
  vec3 f = g - i0f;
  ivec3 c0 = ivec3(i0f) + ivec3(cam);
  ivec3 origin = ivec3(cam) - LF_HALF;
  vec3 hsum = vec3(0.0);
  float asum = 0.0;
  float lsum = 0.0;
  float wsum = 0.0;
  for (int i = 0; i < 8; i++) {
    ivec3 o = ivec3(i & 1, (i >> 1) & 1, (i >> 2) & 1);
    ivec3 c = c0 + o;
    ivec3 w = c - origin;
    if (any(lessThan(w, ivec3(0))) || any(greaterThanEqual(w, LF_SIZE))) {
      continue;
    }
    vec3 wt3 = mix(vec3(1.0) - f, f, vec3(o));
    float wt = wt3.x * wt3.y * wt3.z;
    vec4 s = texelFetch(lightfieldTex, c & LF_MASK, 0);
    float valid = step(0.04, max(s.r, max(s.g, s.b)));
    float a = s.a * wt * valid;
    lsum += a;
    wsum += wt;
    hsum += s.rgb * a;
    asum += a;
  }
  tint = lf_tint(hsum / max(asum, 0.0001));
  lvl = lsum / max(wsum, 0.0001);
  return clamp(asum * 3.0, 0.0, 1.0) * fade;
}
#if COLORED_LIGHT_REDSTONE_WIRE == 1
// One lookup of the cell in front of the surface: true when any emitter reaches it. Redstone blocks and wire give no
// vanilla block light, so open ground has no other sign of them.
bool lf_near(vec3 rel, vec3 n) {
  vec3 cam = floor(cameraPosition);
  ivec3 c = ivec3(floor(rel + (cameraPosition - cam) + n * 0.55)) + ivec3(cam);
  ivec3 w = c - (ivec3(cam) - LF_HALF);
  if (any(lessThan(w, ivec3(0))) || any(greaterThanEqual(w, LF_SIZE))) {
    return false;
  }
  return texelFetch(lightfieldTex, c & LF_MASK, 0).a > 0.02;
}
#endif
vec4 lf_debug_raw(vec3 rel, vec3 n) {
  vec3 cam = floor(cameraPosition);
  vec3 p = rel + (cameraPosition - cam) + n * 0.55;
  return texelFetch(lightfieldTex, (ivec3(floor(p)) + ivec3(cam)) & LF_MASK, 0);
}
#endif

#ifdef LF_HAND_LIGHT
// One point light at the player (eyePosition keeps it on the player body in third person; a zero eyePosition means the
// uniform is missing, then the camera is used). Reach is half the item light level in blocks, quadratic falloff, no
// shadows. d is softened so the hand, which sits about 0.6 blocks from the eye, does not blow out.
vec3 lf_held_color(int id) {
#ifdef LF_ACTIVE
  return lf_tint(lf_item_color(id));
#else
  return LF_WARM;
#endif
}

vec3 lf_hand_light(vec3 n, vec3 rel) {
  bool has_eye = dot(eyePosition, eyePosition) > 0.0001;
  vec3 lp = (has_eye ? eyePosition - cameraPosition : vec3(0.0)) + vec3(0.0, -0.45, 0.0);
  vec3 to_l = lp - rel;
  float d = sqrt(dot(to_l, to_l) + 0.25);
  float facing = clamp(dot(n, to_l / d) * 0.6 + 0.4, 0.0, 1.0);
  vec3 sum = vec3(0.0);
  if (heldBlockLightValue > 0) {
    float lvl = float(heldBlockLightValue);
    float k = clamp(1.0 - d / (lvl * 0.5), 0.0, 1.0);
    sum += lf_held_color(heldItemId) * (k * k * lvl / 15.0);
  }
  if (heldBlockLightValue2 > 0) {
    float lvl = float(heldBlockLightValue2);
    float k = clamp(1.0 - d / (lvl * 0.5), 0.0, 1.0);
    sum += lf_held_color(heldItemId2) * (k * k * lvl / 15.0);
  }
  return sum * facing * (1.5 * LIGHT_BLOCK_INTENSITY);
}
#endif

// rel is the camera relative world position. LOD pixels (GB_FLAG_LOD) and other dimensions get the warm default.
vec3 block_light(float lm_block, float lm_sky, vec3 n_world, vec3 rel, int flags) {
  vec3 base = LF_WARM;
  float w = 0.0;
  float lm_eff = lm_block;
#ifdef LF_SAMPLE
#if COLORED_LIGHT_REDSTONE_WIRE == 1
  // Redstone wire and blocks light the field but not the vanilla lightmap, so places near an emitter must read it too.
  if ((flags & GB_FLAG_LOD) == 0 && (lm_block > 0.02 || lm_sky < LF_DARK_SKY || lf_near(rel, n_world))) {
#else
  if ((flags & GB_FLAG_LOD) == 0 && lm_block > 0.02) {
#endif
    vec3 tint;
    float lvl;
    w = lf_sample(rel, n_world, tint, lvl);
    base = mix(LF_WARM, tint, w);
    lm_eff = mix(lm_block, max(lm_block, lvl), w);
  }
#endif
  vec3 col = base * mix(block_light_curve(lm_block), lf_curve(lm_eff), w);
#ifdef LS_SAMPLE
  if ((flags & GB_FLAG_LOD) == 0 && lm_block > 0.02) {
    col *= ls_shadow(rel, n_world);
  }
#endif
#ifdef LF_HAND_LIGHT
  if ((flags & GB_FLAG_LOD) == 0 && (heldBlockLightValue > 0 || heldBlockLightValue2 > 0)) {
    col += lf_hand_light(n_world, rel);
  }
#endif
  return col;
}

#endif

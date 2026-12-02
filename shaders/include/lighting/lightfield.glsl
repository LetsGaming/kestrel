#ifndef INCLUDE_LIGHTFIELD
#define INCLUDE_LIGHTFIELD 1

// Colored light hue field. Window of 128 x 64 x 128 voxels centered on floor(cameraPosition), addressed as a torus:
// image index = world cell & LF_MASK. Voxel codes in lightvoxel: 0 empty, 1..LF_TABLE_COUNT table emitter (wire ids from LF_WIRE_FIRST only with COLORED_LIGHT_REDSTONE_WIRE),
// 64..79 decodes as a generic emitter of level code - 64 but nothing writes it, 255 opaque. lightfield holds rgb = max-normalized hue, a = level 0..1.

#if COLORED_LIGHT_ENABLE == 1 && DIMENSION == 0
#define LF_ACTIVE 1
#endif

#if defined(LF_ACTIVE) && COLORED_LIGHT_QUALITY != 0
#define LF_PHASE1_ACTIVE 1
#endif

#define LF_SIZE ivec3(128, 64, 128)
#define LF_HALF ivec3(64, 32, 64)
#define LF_MASK ivec3(127, 63, 127)

#define LF_VOXEL_GENERIC 64u
#define LF_VOXEL_OPAQUE 255u
#define LF_TABLE_COUNT 43
#define LF_WIRE_FIRST 41

#if COLORED_LIGHT_REDSTONE_WIRE == 1
#define LF_VOXEL_MAX LF_TABLE_COUNT
#else
#define LF_VOXEL_MAX (LF_WIRE_FIRST - 1)
#endif

// Level boost at the emitter: 3 levels for every emitter of vanilla level 8 or more. Weaker emitters get up to 1.5 more,
// reaching the full amount at level 7, so a weak colored light stays visible against the steep colored curve.
#define LF_BOOST_BASE 3.0
#define LF_BOOST_WEAK 1.5

#define LF_WARM vec3(1.0, 0.62, 0.30)
#define LF_BLEND_SHARPNESS 14.0
#define LF_CURVE_EXP 3.6
#define LF_CURVE_GAIN 2.2

const vec3 LF_EMIT_COLOR[44] = vec3[44](
  vec3(1.0, 0.62, 0.30),
  vec3(1.0, 0.62, 0.30),
  vec3(0.25, 0.70, 1.0),
  vec3(1.0, 0.66, 0.32),
  vec3(0.25, 0.70, 1.0),
  vec3(1.0, 0.55, 0.22),
  vec3(0.25, 0.70, 1.0),
  vec3(1.0, 0.50, 0.15),
  vec3(0.25, 0.70, 1.0),
  vec3(1.0, 0.42, 0.10),
  vec3(1.0, 0.78, 0.40),
  vec3(0.60, 0.88, 1.0),
  vec3(1.0, 0.58, 0.26),
  vec3(1.0, 0.58, 0.22),
  vec3(1.0, 0.62, 0.30),
  vec3(1.0, 0.60, 0.28),
  vec3(1.0, 0.66, 0.30),
  vec3(0.98, 0.72, 0.33),
  vec3(0.92, 0.76, 0.40),
  vec3(1.0, 0.68, 0.34),
  vec3(0.72, 0.45, 1.0),
  vec3(0.92, 0.88, 1.0),
  vec3(1.0, 0.80, 0.30),
  vec3(0.40, 1.0, 0.45),
  vec3(1.0, 0.50, 0.92),
  vec3(0.85, 0.95, 1.0),
  vec3(0.55, 0.22, 1.0),
  vec3(1.0, 0.32, 0.06),
  vec3(0.80, 0.28, 1.0),
  vec3(0.60, 0.28, 0.95),
  vec3(0.45, 0.85, 1.0),
  vec3(0.55, 0.55, 1.0),
  vec3(0.25, 0.85, 0.70),
  vec3(1.0, 0.22, 0.12),
  vec3(1.0, 0.55, 0.20),
  vec3(1.0, 0.26, 0.14),
  vec3(0.97, 0.74, 0.38),
  vec3(1.0, 0.60, 0.28),
  vec3(1.0, 0.66, 0.30),
  vec3(0.98, 0.72, 0.33),
  vec3(0.92, 0.76, 0.40),
  vec3(1.0, 0.07, 0.04),
  vec3(1.0, 0.10, 0.05),
  vec3(1.0, 0.10, 0.05)
);

const float LF_EMIT_LEVEL[44] = float[44](
  0.0, 14.0, 10.0, 15.0, 10.0, 15.0, 10.0, 15.0, 10.0, 15.0,
  15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 12.0, 8.0, 4.0, 6.0,
  5.0, 14.0, 15.0, 15.0, 15.0, 15.0, 10.0, 3.0, 10.0, 11.0,
  15.0, 7.0, 7.0, 7.0, 13.0, 9.0, 14.0, 15.0, 15.0, 15.0, 15.0, 11.0, 9.0, 6.0
);

// The window as every program sees it. A cell w counts from the corner of the window, 0 to LF_SIZE - 1 on each axis. The
// corner is the camera cell minus LF_HALF. A world cell maps to an image index with lf_index (torus).
ivec3 lf_origin(ivec3 camera_cell) {
  return camera_cell - LF_HALF;
}

bool lf_outside(ivec3 w) {
  return any(lessThan(w, ivec3(0))) || any(greaterThanEqual(w, LF_SIZE));
}

ivec3 lf_index(ivec3 cell) {
  return cell & LF_MASK;
}

// 1 in the inner 70 percent of the window, 0 at its edge on every axis, p in blocks from the center. The window is 64 blocks high
// and 128 wide, so the radial fade of the colored light alone leaves the top and bottom of the window at full strength.
float lf_box_fade(vec3 p) {
  vec3 q = abs(p) / vec3(LF_HALF);
  float e = max(q.x, max(q.y, q.z));
  float t = clamp((e - 0.7) / 0.3, 0.0, 1.0);
  return 1.0 - t * t * (3.0 - 2.0 * t);
}

void lf_emitter(uint code, out vec3 color, out float level) {
  color = LF_WARM;
  level = 0.0;
  if (code >= LF_VOXEL_GENERIC && code < LF_VOXEL_GENERIC + 16u) {
    level = float(code - LF_VOXEL_GENERIC) / 15.0;
  } else if (code >= 1u && code <= uint(LF_TABLE_COUNT)) {
    color = LF_EMIT_COLOR[int(code)];
    float base_level = LF_EMIT_LEVEL[int(code)];
    float boost = LF_BOOST_BASE + (base_level < 8.0 ? LF_BOOST_WEAK * clamp((base_level - 3.0) / 4.0, 0.0, 1.0) : 0.0);
    level = min(15.0, base_level + boost) / 15.0;
  }
}

vec3 lf_item_color(int id) {
  if (id >= 1 && id <= LF_TABLE_COUNT) {
    return LF_EMIT_COLOR[id];
  }
  return LF_WARM;
}

#endif

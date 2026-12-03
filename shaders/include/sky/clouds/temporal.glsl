#ifndef INCLUDE_CLOUDS_TEMPORAL
#define INCLUDE_CLOUDS_TEMPORAL 1

// Reprojection and history of the cloud buffer for the dev switches CLOUD_DEV_REPROJECT and CLOUD_DEV_AMORTIZE.
// colortex9 holds the colour history, colortex14 the cloud distance (r) and wind multiple (g) of each texel. Both are
// kept between frames and read in the pass that writes them. Fragment stage of deferred_clouds.glsl only.

uniform sampler2D colortex9;
uniform sampler2D colortex14;

// A longer camera step in one frame is a teleport or a respawn, and the history is not usable.
const float CLOUD_JUMP_BLOCKS = 32.0;
// A longer frame is a stall. The limit keeps the history from being thrown far away.
const float CLOUD_DT_MAX = 0.25;

// Previous position, relative to the previous camera, of the cloud feature at dir * dist. The density is sampled at
// p.xz + cloud_wind(time), so a feature was CLOUD_WIND_VEC * frameTime further along that vector one frame ago.
vec3 cloud_prev_rel(vec3 dir, float dist, float windk) {
  vec2 drift = CLOUD_WIND_VEC * (windk * clamp(frameTime, 0.0, CLOUD_DT_MAX));
  return dir * dist + (cameraPosition - previousCameraPosition) + vec3(drift.x, 0.0, drift.y);
}

// False behind the previous camera, outside the previous screen and after a camera jump.
bool cloud_prev_uv(vec3 dir, vec2 aux, out vec2 puv) {
  puv = vec2(0.0);
  if (length(cameraPosition - previousCameraPosition) > CLOUD_JUMP_BLOCKS) {
    return false;
  }
  vec3 pv = mat3(gbufferPreviousModelView) * cloud_prev_rel(dir, aux.x, aux.y);
  vec4 pc = gbufferPreviousProjection * vec4(pv, 1.0);
  if (pc.w <= 0.0001) {
    return false;
  }
  puv = pc.xy / pc.w * 0.5 + 0.5;
  return all(greaterThanEqual(puv, vec2(0.0))) && all(lessThanEqual(puv, vec2(1.0)));
}

bool cloud_is_marker(float a) {
  return a > 0.5 * (1.0 + CLOUD_SKIPPED_A);
}

vec4 cloud_cr_weights(float f) {
  float f2 = f * f;
  float f3 = f2 * f;
  return vec4(-0.5 * f3 + f2 - 0.5 * f, 1.5 * f3 - 2.5 * f2 + 1.0, -1.5 * f3 + 2.0 * f2 + 0.5 * f, 0.5 * f3 - 0.5 * f2);
}

// Catmull-Rom, limited to the range of the 2 by 2 inner texels, so repeated resampling blurs less and does not ring.
// Bilinear where an outer texel was not marched. False when an inner texel was not marched or the history is empty. The
// aux value is the bilinear blend weighted by the opacity of each texel.
bool cloud_history(vec2 puv, out vec4 color, out vec2 aux) {
  color = vec4(0.0, 0.0, 0.0, 1.0);
  aux = vec2(0.0);
  ivec2 hi = textureSize(colortex9, 0) - 1;
  vec2 hp = puv * (vec2(viewWidth, viewHeight) / CLOUD_BUF_DIV) - 0.5;
  ivec2 i0 = ivec2(floor(hp));
  vec2 fr = hp - vec2(i0);
  vec4 wx = cloud_cr_weights(fr.x);
  vec4 wy = cloud_cr_weights(fr.y);
  vec4 cubic = vec4(0.0);
  vec4 lin = vec4(0.0);
  vec4 lo = vec4(65000.0);
  vec4 up = vec4(-65000.0);
  vec2 aux_op = vec2(0.0);
  vec2 aux_lin = vec2(0.0);
  float op = 0.0;
  bool full = true;
  for (int j = 0; j < 4; j++) {
    for (int i = 0; i < 4; i++) {
      ivec2 tc = clamp(i0 + ivec2(i - 1, j - 1), ivec2(0), hi);
      vec4 t = texelFetch(colortex9, tc, 0);
      bool inner = (i == 1 || i == 2) && (j == 1 || j == 2);
      if (cloud_is_marker(t.a)) {
        if (inner) {
          return false;
        }
        full = false;
        continue;
      }
      cubic += t * (wx[i] * wy[j]);
      if (inner) {
        float w = (i == 1 ? 1.0 - fr.x : fr.x) * (j == 1 ? 1.0 - fr.y : fr.y);
        vec2 x = texelFetch(colortex14, tc, 0).rg;
        float o = w * saturate(1.0 - t.a);
        lin += t * w;
        lo = min(lo, t);
        up = max(up, t);
        aux_op += x * o;
        op += o;
        aux_lin += x * w;
      }
    }
  }
  if (lin.a <= 0.0 && lin.r + lin.g + lin.b <= 0.0) {
    return false;
  }
  color = full ? clamp(cubic, lo, up) : lin;
  color.a = saturate(color.a);
  aux = op > 0.0001 ? aux_op / op : aux_lin;
  return true;
}

// Distance and wind multiple of a blend of the current sample (weight 1 - k) and the history (weight k), each weighted
// by its opacity. cur_a and hist_a are transmittances.
vec2 cloud_aux_blend(vec2 cur, float cur_a, vec2 hist, float hist_a, float k) {
  float wc = (1.0 - k) * saturate(1.0 - cur_a);
  float wh = k * saturate(1.0 - hist_a);
  return wc + wh > 0.0001 ? (cur * wc + hist * wh) / (wc + wh) : cur;
}

// Screen movement of the history position, in the units of the weight curves of cloud_accumulate.
float cloud_shift_px(vec2 puv) {
  return length(puv * (vec2(viewWidth, viewHeight) / CLOUD_BUF_DIV) - gl_FragCoord.xy) * (0.5 * CLOUD_BUF_DIV);
}

// Share of the history that a fast camera takes away from clouds nearer than about 500 blocks.
float cloud_near_cut(float tcloud) {
  float moved = length(cameraPosition - previousCameraPosition);
  return (1.0 - smoothstep(300.0, 700.0, tcloud)) * smoothstep(1.5, 6.0, moved);
}

float cloud_transmittance_guard(float cur_a, float hist_a) {
  float da = abs(hist_a - cur_a);
  return da > 0.9 ? 1.0 - smoothstep(0.9, 1.0, da) : 1.0;
}

#endif

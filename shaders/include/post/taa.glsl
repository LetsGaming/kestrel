#ifndef INCLUDE_TAA
#define INCLUDE_TAA 1

#include "/include/post/post_uniforms.glsl"

float taa_halton(int index, int base) {
  float f = 1.0;
  float r = 0.0;
  int i = index;
  for (int k = 0; k < 8; k++) {
    if (i <= 0) {
      break;
    }
    f /= float(base);
    r += f * float(i % base);
    i /= base;
  }
  return r;
}

// Sub pixel jitter in pixels, range -0.5 to 0.5, period 16. frame must not be negative. Zero when TAA is off.
vec2 taa_jitter_px(int frame) {
#if TAA_ENABLED
  int i = (frame % 16) + 1;
  return vec2(taa_halton(i, 2), taa_halton(i, 3)) - vec2(0.5);
#else
  return vec2(0.0);
#endif
}

#ifndef LOD_PATH
// Gbuffers vertex stage: gl_Position.xy += taa_jitter_ndc() * gl_Position.w;
vec2 taa_jitter_ndc() {
  return taa_jitter_px(frameCounter) * 2.0 / vec2(viewWidth, viewHeight);
}

// Screen passes that rebuild positions from the pixel center: use this uv with the depth of that pixel.
vec2 taa_unjitter_uv(vec2 uv) {
  return uv - taa_jitter_px(frameCounter) / vec2(viewWidth, viewHeight);
}
#endif

#if defined(STAGE_FRAGMENT) && defined(PASS_SCREEN) && TAA_ENABLED

#include "/include/math.glsl"
#include "/include/gbuffer.glsl"
#include "/include/space.glsl"

float taa_depth_code(float dist) {
  return max(1.0 / 255.0, clamp(log2(1.0 + dist) / 13.0, 0.0, 1.0));
}

// uv0 is the unjittered uv of the pixel. Returns the unjittered uv of the same surface point in the previous frame.
bool taa_reproject(vec2 uv0, float depth, out vec2 uv_prev, out float cur_dist, out float prev_dist) {
  vec3 rel = view_to_world_rel(view_pos_from_depth(uv0, depth));
  vec3 prev_rel = rel;
  if (depth < 1.0) {
    // Whole blocks and fractions apart: a float camera position is only exact to 1/512 block 30000 blocks out.
    prev_rel = rel + (vec3(cameraPositionInt - previousCameraPositionInt) + (cameraPositionFract - previousCameraPositionFract));
  }
  cur_dist = length(rel);
  prev_dist = length(prev_rel);
  uv_prev = vec2(0.0);
  vec3 pv = (gbufferPreviousModelView * vec4(prev_rel, 1.0)).xyz;
  vec4 pc = gbufferPreviousProjection * vec4(pv, 1.0);
  if (pc.w <= 0.0) {
    return false;
  }
  uv_prev = pc.xy / pc.w * 0.5 + 0.5;
  return true;
}

// colortex5 (history, never cleared): rgb the resolved color, a the depth code (taa_depth_code). Writer and only reader:
// composite5.
vec4 taa_hist_texel(ivec2 q) {
  ivec2 top = ivec2(viewWidth, viewHeight) - ivec2(1);
  return texelFetch(colortex5, clamp(q, ivec2(1), top), 0);
}

vec4 taa_catmull(float f) {
  float f2 = f * f;
  float f3 = f2 * f;
  return vec4(-0.5 * f3 + f2 - 0.5 * f,
              1.5 * f3 - 2.5 * f2 + 1.0,
              -1.5 * f3 + 2.0 * f2 + 0.5 * f,
              0.5 * f3 - 0.5 * f2);
}

// Catmull-Rom with the four corner taps dropped (12 fetches).
vec3 taa_history_cubic(vec2 uv) {
  vec2 p = uv * vec2(viewWidth, viewHeight) - vec2(0.5);
  ivec2 ip = ivec2(floor(p));
  vec2 fp = p - floor(p);
  vec4 wx = taa_catmull(fp.x);
  vec4 wy = taa_catmull(fp.y);
  vec3 acc = vec3(0.0);
  float wsum = 0.0;
  for (int j = 0; j < 4; j++) {
    for (int i = 0; i < 4; i++) {
      bool corner = (i == 0 || i == 3) && (j == 0 || j == 3);
      if (!corner) {
        float w = wx[i] * wy[j];
        acc += taa_hist_texel(ip + ivec2(i - 1, j - 1)).rgb * w;
        wsum += w;
      }
    }
  }
  return max(acc / wsum, vec3(0.0));
}

vec3 taa_clip(vec3 lo, vec3 hi, vec3 h) {
  vec3 center = 0.5 * (lo + hi);
  vec3 ext = 0.5 * (hi - lo) + vec3(0.0005);
  vec3 v = h - center;
  vec3 a = abs(v / ext);
  float m = max(a.x, max(a.y, a.z));
  return m > 1.0 ? center + v / m : h;
}

// Input is the display encoded, tonemapped image in colortex2 (alpha holds the gbuffer flags). Outputs: the new history
// color, the depth code stored in the history alpha, and the image to show (sharpened, not stored).
void taa_resolve(ivec2 px, out vec3 hist_rgb, out float depth_code, out vec3 disp_rgb) {
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 top = ivec2(res) - ivec2(1);
  vec2 uv0 = taa_unjitter_uv((vec2(px) + 0.5) / res);
  float depth = combined_depth(px);
  vec4 c4 = texelFetch(colortex2, px, 0);
  vec3 cur = c4.rgb;
  int flags = gb_flags(c4.a);
  bool is_hand = depth < 1.0 && (flags & GB_FLAG_HAND) != 0;
  bool is_entity = depth < 1.0 && (flags & GB_FLAG_ENTITY) != 0;

  vec3 m1 = vec3(0.0);
  vec3 m2 = vec3(0.0);
  vec3 nmin = vec3(1.0);
  vec3 nmax = vec3(0.0);
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec3 s = texelFetch(colortex2, clamp(px + ivec2(i, j), ivec2(0), top), 0).rgb;
      m1 += s;
      m2 += s * s;
      nmin = min(nmin, s);
      nmax = max(nmax, s);
    }
  }
  m1 /= 9.0;
  vec3 sigma = sqrt(max(m2 / 9.0 - m1 * m1, vec3(0.0)));
  float gamma = is_entity ? 0.7 : 1.25;
  vec3 lo = max(nmin, m1 - gamma * sigma);
  vec3 hi = min(nmax, m1 + gamma * sigma);

  vec2 uvp;
  float cur_dist;
  float prev_dist;
  bool ok = taa_reproject(uv0, depth, uvp, cur_dist, prev_dist);
  depth_code = taa_depth_code(cur_dist);
  vec2 uvh = uvp + taa_jitter_px(frameCounter) / res;
  ok = ok && !is_hand && all(greaterThan(uvh, vec2(0.0))) && all(lessThan(uvh, vec2(1.0)));

  vec3 result = cur;
  if (ok) {
    ivec2 hp = clamp(ivec2(uvh * res), ivec2(1), top);
    float ha = texelFetch(colortex5, hp, 0).a;
    if (ha > 0.002 && abs(ha - taa_depth_code(prev_dist)) < 0.02) {
      vec3 h = taa_clip(lo, hi, taa_history_cubic(uvh));
      float vel = length((uv0 - uvp) * res);
      float b = mix(TAA_BLEND, max(TAA_BLEND, 0.45), smoothstep(0.5, 6.0, vel));
      if (is_entity) {
        b = max(b, 0.35);
      }
      float wc = b / (1.0 + luma(cur));
      float wh = (1.0 - b) / (1.0 + luma(h));
      result = (cur * wc + h * wh) / (wc + wh);
    }
  }
  hist_rgb = result;
  vec3 d = clamp((result - m1) * TAA_SHARPEN, vec3(-0.08), vec3(0.08));
  disp_rgb = saturate(result + d);
}

#endif

#endif

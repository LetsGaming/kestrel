#ifndef INCLUDE_WETNESS
#define INCLUDE_WETNESS 1

#if WETNESS_QUALITY > 0 && DIMENSION == 0
#define WET_ACTIVE 1

#include "/include/math.glsl"
#include "/include/noise.glsl"
#include "/include/gbuffer.glsl"
#include "/include/lighting/ambient.glsl"

float wet_vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = p - i;
  vec2 u = f * f * (3.0 - 2.0 * f);
  ivec2 ci = ivec2(i);
  float a = hash12(ci);
  float b = hash12(ci + ivec2(1, 0));
  float c = hash12(ci + ivec2(0, 1));
  float d = hash12(ci + ivec2(1, 1));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

#if WETNESS_QUALITY >= 2 || PUDDLE_LOOK == 1
#include "/include/lighting/ripples.glsl"
#endif

// Returns (wet, puddle, rim, depth), all 0 to 1. a is the sRGB albedo. Wet scales the darkening, puddle marks standing
// water, rim is a wide wet band that also covers the puddle, depth is 0 at the puddle edge and 1 in the deep center.
// The wet state is the larger of the smoothed Iris wetness (slow drying) and rainStrength (instant onset), so the
// ground reacts as soon as rain starts even when the smoothing lags.
// Roof test: the sky light of the pixel, so covered ground stays dry. Bright desaturated albedo (snow, quartz) and
// green albedo (grass, leaves) are damped by color, because the gbuffer carries no material id yet.
// The puddle field is two noise octaves (about 12 and 4 blocks) plus a 2 block octave for irregular outlines, biased
// by the albedo luma so darker texels fill first. No per surface mean luma exists, so a fixed mean is used, and the
// bias is zero for near black albedo.
vec4 wet_amount(vec3 a, vec3 n, float sky_lm, vec3 rel, float dist, int flags) {
  float wt = max(wetness, rainStrength);
  if (wt < 0.003 || (flags & (GB_FLAG_ENTITY | GB_FLAG_HAND | GB_FLAG_EMISSIVE)) != 0) {
    return vec4(0.0);
  }
  float expo = smoothstep(0.8, 0.95, sky_lm);
  float snow = smoothstep(0.78, 0.9, min(a.r, min(a.g, a.b)));
  float fol = saturate((a.g - max(a.r, a.b)) * 8.0);
  float mat_k = (1.0 - snow) * (1.0 - 0.65 * fol);
  float w = wt * expo * mat_k * mix(0.55, 1.0, smoothstep(0.7, 0.95, n.y));
  float p = 0.0;
  float rim = 0.0;
  float depth = 0.0;
  if ((flags & GB_FLAG_LOD) == 0) {
    float lvl = saturate((wt - 0.12) * 1.5) * PUDDLE_AMOUNT * expo * (1.0 - fol) * (1.0 - snow);
    if (lvl > 0.01) {
      float gate = smoothstep(0.97, 0.995, n.y) * far_fade(dist, 70.0, 180.0);
      // gate 0 gives p = 0 and rim = 0 exactly. depth only reaches the output multiplied by p, so it stays 0 here.
      if (gate > 0.0) {
        vec2 wp = rel.xz + cameraPosition.xz;
        float m = wet_vnoise(wp * 0.085) * 0.55 + wet_vnoise(wp * 0.23 + 31.7) * 0.3 + wet_vnoise(wp * 0.45 + 77.3) * 0.15;
        float lum = luma(a);
#if PUDDLE_LOOK == 1
        float bias = lum > 0.02 ? clamp(0.18 * (0.38 - lum), -0.04, 0.04) : 0.0;
#else
        float bias = lum > 0.02 ? clamp(0.5 * (0.38 - lum), -0.12, 0.12) : 0.0;
#endif
        float field = m + (wet_vnoise(wp * 0.4 + 11.9) - 0.5) * 0.3 + bias;
        float thr = 0.76 - 0.22 * lvl;
#if PUDDLE_LOOK == 1
        p = smoothstep(thr, thr + 0.2, field) * gate;
#else
        p = smoothstep(thr, thr + 0.09, field) * gate;
#endif
        depth = smoothstep(thr + 0.03, thr + 0.3, field);
        rim = smoothstep(thr - 0.14, thr, field) * gate;
      }
      w = saturate(w * (0.9 + 0.3 * rim));
    }
  }
  return vec4(w, p, rim, depth);
}

// Wet surfaces darken and saturate: a power curve on linear albedo. The puddle part scales with depth, so a shallow
// edge keeps the surface texture. The rim outside the puddle is darkened by a flat factor.
vec3 wet_darken(vec3 alb, vec4 wp) {
  if (wp.x <= 0.0 && wp.z <= 0.0) {
    return alb;
  }
  vec3 c = pow(max(alb, vec3(0.0)), vec3(1.0 + 0.55 * wp.x + wp.y * (0.25 + 0.85 * wp.w)));
  return c * mix(1.0, 0.68, wp.z * (1.0 - wp.y));
}

// Sky reflection through fresnel plus a GGX sun glint. Puddles are smooth, deeper ones more so (roughness 0.2 to
// 0.07), the rim is semi smooth, other wet up facing surfaces rough (0.45) and only at quality 2. There is no screen
// space reflection: only the sky is reflected, so trees and buildings do not show in puddles. LOD pixels never reach
// this function.
vec3 wet_shade(vec3 col, vec3 n, vec3 rel, vec3 dir, float dist, float sun_vis, vec4 wp) {
  float p = wp.y;
  float rim = wp.z;
  float depth = wp.w;
  float k = max(p * mix(0.55, 1.0, depth), rim * 0.2);
  float sheen = 0.0;
#if WETNESS_QUALITY >= 2
  sheen = wp.x * smoothstep(0.8, 0.97, n.y);
  k = max(k, sheen * 0.6);
#endif
  float ks = max(max(p, sheen), rim * 0.3);
  if (ks < 0.003) {
    return col;
  }
  vec3 nn = n;
  float crest = 0.0;
  vec2 wxz = rel.xz + cameraPosition.xz;
#if WETNESS_QUALITY >= 2 || PUDDLE_LOOK == 1
#if WETNESS_QUALITY >= 2
  const float RIP_GAIN = 1.0;
#else
  const float RIP_GAIN = 0.5;
#endif
  float rip = far_fade(dist, 24.0, 64.0) * p * mix(0.5, 1.0, depth) * rainStrength * RIP_GAIN;
  if (rip > 0.01) {
    vec3 rp = wet_ripples(wxz, frameTimeCounter, rainStrength);
    nn = normalize(vec3(-rp.x * rip, 1.0, -rp.y * rip));
    crest = rp.z * rip;
  }
#endif
#if PUDDLE_LOOK == 1
  if (p > 0.003) {
    float t = frameTimeCounter * 0.07;
    vec2 g = vec2(wet_vnoise(wxz * 0.9 + t) - 0.5, wet_vnoise(wxz * 0.9 + 17.3 - t) - 0.5);
    nn = normalize(nn + vec3(g.x, 0.0, g.y) * (0.06 * p));
  }
#endif
  float rough = mix(mix(0.45, 0.28, rim), mix(0.2, 0.07, depth), p);
  if (p > 0.003) {
    rough = clamp(rough * (0.75 + 0.5 * wet_vnoise(wxz * 3.1 + 5.3)), 0.04, 0.6);
  }
  float ndv = saturate(dot(nn, -dir));
  float fres = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
  fres = saturate(fres + crest * 0.5);
#if WETNESS_QUALITY < 2
  // No ripples or sheen at Standard: a reflectance floor keeps the puddles readable when looking down.
  fres = max(fres, p * (0.22 + 0.22 * depth));
#endif
  vec3 rdir = reflect(dir, nn);
  rdir = normalize(mix(rdir, nn, (1.0 - p) * 0.6));
  rdir.y = max(rdir.y, 0.02);
  col = mix(col, sky_radiance(rdir), fres * k);

  vec3 l = light_direction();
  vec3 h = safe_normalize(l - dir, nn);
  float nh = saturate(dot(nn, h));
  float nl = saturate(dot(nn, l));
  float a2 = rough * rough * rough * rough;
  float dd = nh * nh * (a2 - 1.0) + 1.0;
  float ggx = a2 / (3.14159265 * dd * dd);
  float vh = saturate(dot(-dir, h));
  float fh = 0.02 + 0.98 * pow(1.0 - vh, 5.0);
  vec3 spec = light_color() * (ggx * fh * 0.25 / max(ndv, 0.1) * smoothstep(0.0, 0.1, nl) * sun_vis * ks);
  return col + min(spec, vec3(12.0));
}

#endif

#endif

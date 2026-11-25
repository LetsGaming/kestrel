#ifndef INCLUDE_UW_MAP
#define INCLUDE_UW_MAP 1

#include "/include/math.glsl"

// Underwater direction map (UNDERWATER_MIRROR 3 or 4). The mirror zone around the sky window shows the water column in
// directions below the horizon, which are off screen when the camera looks up. The pass deferred5 keeps a map of the
// shaded scene by world direction, so what the camera saw a moment ago can still be mirrored.
// Layout (size.buffer.colortex14 and colortex15, 256 by 64, or 512 by 128 with UNDERWATER_MAP_RES 512): u is the azimuth of the direction, v the elevation from
// UW_MAP_EL0 to UW_MAP_EL1. colortex14 holds the scene color (rgb, fog from the eye included) and the confidence (a).
// colortex15 holds the hit depth below the eye in blocks (r).
#if UW_PHYS && !UW_SKYVIEW && UNDERWATER_MIRROR >= 3 && DIMENSION == 0 && !defined(LOD_PATH)
#define UWMAP_ACTIVE 1

const float UW_MAP_EL0 = -1.0471976;
const float UW_MAP_EL1 = 0.1745329;

vec2 uw_map_uv(vec3 d) {
  float u = atan(d.z, d.x) * 0.15915494 + 0.5;
  float v = (asin(clamp(d.y, -1.0, 1.0)) - UW_MAP_EL0) / (UW_MAP_EL1 - UW_MAP_EL0);
  return vec2(u, clamp(v, 0.0, 1.0));
}

vec3 uw_map_dir(vec2 uv) {
  float az = (uv.x - 0.5) * 6.2831853;
  float el = mix(UW_MAP_EL0, UW_MAP_EL1, uv.y);
  float ce = cos(el);
  return vec3(cos(az) * ce, sin(el), sin(az) * ce);
}

#ifdef STAGE_FRAGMENT
uniform sampler2D colortex14;
uniform sampler2D colortex15;

ivec2 uw_map_px(vec3 d) {
  ivec2 hs = textureSize(colortex14, 0);
  vec2 uv = uw_map_uv(d);
  return ivec2(min(int(uv.x * float(hs.x)), hs.x - 1) , min(int(uv.y * float(hs.y)), hs.y - 1));
}

// Bilinear sample with the azimuth wrapped. Returns the color times the confidence in rgb and the confidence in a, so
// texels without data do not darken the average.
vec4 uw_map_bilinear(vec2 uv) {
  ivec2 hs = textureSize(colortex14, 0);
  vec2 pf = uv * vec2(hs) - 0.5;
  ivec2 b0 = ivec2(floor(pf));
  vec2 f = pf - vec2(b0);
#if !UNDERWATER_MAP_SMOOTH
  f = f * f * (3.0 - 2.0 * f);
#endif
  int x0 = (b0.x % hs.x + hs.x) % hs.x;
  int x1 = (x0 + 1) % hs.x;
  int y0 = clamp(b0.y, 0, hs.y - 1);
  int y1 = clamp(b0.y + 1, 0, hs.y - 1);
  vec4 a = texelFetch(colortex14, ivec2(x0, y0), 0);
  vec4 b = texelFetch(colortex14, ivec2(x1, y0), 0);
  vec4 c = texelFetch(colortex14, ivec2(x0, y1), 0);
  vec4 d = texelFetch(colortex14, ivec2(x1, y1), 0);
  a.rgb *= a.a;
  b.rgb *= b.a;
  c.rgb *= c.a;
  d.rgb *= d.a;
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Bilinear hit depth (x) and confidence (y) at uv. The depth is averaged with the confidence as the weight, so texels
// without data do not pull it. A nearest read of the depth jumps at every texel border and the mirror lookup direction
// follows it.
vec2 uw_map_dc(vec2 uv) {
  ivec2 hs = textureSize(colortex14, 0);
  vec2 pf = uv * vec2(hs) - 0.5;
  ivec2 b0 = ivec2(floor(pf));
  vec2 f = pf - vec2(b0);
  int x0 = (b0.x % hs.x + hs.x) % hs.x;
  int x1 = (x0 + 1) % hs.x;
  int y0 = clamp(b0.y, 0, hs.y - 1);
  int y1 = clamp(b0.y + 1, 0, hs.y - 1);
  vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
  vec4 cf = vec4(texelFetch(colortex14, ivec2(x0, y0), 0).a, texelFetch(colortex14, ivec2(x1, y0), 0).a,
                 texelFetch(colortex14, ivec2(x0, y1), 0).a, texelFetch(colortex14, ivec2(x1, y1), 0).a);
  vec4 dp = vec4(texelFetch(colortex15, ivec2(x0, y0), 0).r, texelFetch(colortex15, ivec2(x1, y0), 0).r,
                 texelFetch(colortex15, ivec2(x0, y1), 0).r, texelFetch(colortex15, ivec2(x1, y1), 0).r);
  vec4 wc = w * cf;
  return vec2(dot(wc, dp) / max(wc.x + wc.y + wc.z + wc.w, 0.0001), dot(w, cf));
}
#endif
#endif

#endif

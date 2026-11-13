#ifndef INCLUDE_WATER_VIEW
#define INCLUDE_WATER_VIEW 1

// What the camera sees under water and through water: the sky window above a swimmer and the refracted scene behind a
// water surface. Include after settings.glsl and uniforms.glsl.

#include "/include/math.glsl"
#include "/include/space.glsl"
#include "/include/sky/sky.glsl"
#include "/include/sky/fog.glsl"

// 1 inside the cone where light leaves the water (cos of the angle to the surface normal above about 0.66), 0 where
// the surface mirrors the inside of the water.
float uw_window(float c) {
  return smoothstep(0.62, 0.72, c);
}

// Premultiplied color of the water surface seen from below. dir is the view direction, nw the wave normal.
vec4 uw_surface_below(vec3 dir, vec3 nw, float sky_lm) {
  float tir = 0.92 * (1.0 - uw_window(dot(dir, nw)));
  return vec4(uw_scatter() * mix(0.5, 1.0, sky_lm) * tir, tir);
}

#ifdef PASS_SCREEN
// Color along dir where nothing opaque is hit while the camera is under water: the compressed sky and the sun inside
// the window, deep water color outside it.
vec3 uw_view(vec3 dir) {
  vec3 deep = uw_scatter();
  float w = uw_window(dir.y);
  if (w <= 0.0) {
    return deep;
  }
  float s_in = sqrt(max(1.0 - dir.y * dir.y, 0.0001));
  float s_out = min(s_in * 1.333, 1.0);
  vec3 rd = vec3(dir.x / s_in * s_out, sqrt(max(1.0 - s_out * s_out, 0.0)), dir.z / s_in * s_out);
  vec3 sky = sky_radiance(rd) + sun_disk(rd);
  return mix(deep, sky * exp(-uw_extinction() * 2.0), w);
}

#if DIMENSION == 0 && WATER_QUALITY >= 1
#define REFRACT_ACTIVE 1

// Wave slope written by the water program: 0.5 plus the slope in both channels, 0 where there is no water.
uniform sampler2D colortex11;

// Pixel of the opaque scene that is seen through the water at px. Returns px when there is no water, when the offset
// would reach an object in front of the water surface, or when WATER_REFRACTION is 0.
ivec2 water_refract_px(ivec2 px) {
  if (WATER_REFRACTION <= 0.0) {
    return px;
  }
  vec2 pk = texelFetch(colortex11, px, 0).rg;
  if (pk.r < 0.01) {
    return px;
  }
  vec2 sl = pk - 0.5;
  vec2 res = vec2(viewWidth, viewHeight);
  float d0 = texelFetch(depthtex0, px, 0).r;
  float d1 = texelFetch(depthtex1, px, 0).r;
  vec3 vp0 = view_pos_from_depth((vec2(px) + 0.5) / res, d0);
  float dist0 = length(vp0);
  float thick = 4.0;
  if (d1 < 1.0) {
    thick = clamp(length(view_pos_from_depth((vec2(px) + 0.5) / res, d1)) - dist0, 0.0, 4.0);
  }
  vec3 dv = mat3(gbufferModelView) * vec3(-sl.x, 0.0, -sl.y);
  float k = 0.25 * thick * WATER_REFRACTION * far_fade(dist0, 60.0, 200.0) / max(-vp0.z, 0.5);
  vec2 off = clamp(dv.xy * k * vec2(gbufferProjection[0][0], gbufferProjection[1][1]) * 0.5, vec2(-0.03), vec2(0.03));
  ivec2 q = clamp(px + ivec2(floor(off * res + 0.5)), ivec2(0), ivec2(res) - 1);
  float dq = texelFetch(depthtex1, q, 0).r;
  if (dq < 1.0 && length(view_pos_from_depth((vec2(q) + 0.5) / res, dq)) < dist0 - 0.2) {
    return px;
  }
  return q;
}
#endif
#endif

#endif

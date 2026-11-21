#ifndef INCLUDE_SSR
#define INCLUDE_SSR 1

// Screen space reflection of the opaque scene on water (REFLECTIONS 1 and 2). Runs in the composite blend pass, where
// colortex0 still holds the scene without water. Include after water_view.glsl, which declares colortex11.

#if defined(REFRACT_ACTIVE) && REFLECTIONS > 0
#define SSR_ACTIVE 1

#include "/include/noise.glsl"
#include "/include/sky/skymap.glsl"

#if REFLECTIONS >= 2
#define SSR_STEPS 16
#else
#define SSR_STEPS 10
#endif
#define SSR_MAX_LEN 64.0
// Brightness limit of a reflected scene sample. A lit white block or an emitter reaches 4 or more in the scene buffer,
// and a Fresnel weight near 1 at grazing views would pass that on as a white sheet and feed the bloom.
#define SSR_HDR_CAP 2.5

// Marches the view space ray p0 + t * r (r normalized) in screen space against the opaque depth. Samples are spaced
// quadratically so the near part of the ray is dense, the first one is moved by jit (0 to 1). A hit needs the ray to
// pass behind a surface by less than a thickness that grows with the step size. Sky pixels and pixels covered by water
// or other translucents never hit (ssr_sky handles the sky). Returns the scene color at the hit in xyz and a 0 to 1 confidence in w.
vec4 ssr_trace(vec3 p0, vec3 r, float jit) {
  vec2 res = vec2(viewWidth, viewHeight);
  float len = SSR_MAX_LEN;
  if (r.z > 0.0) {
    len = min(len, (-near - 0.05 - p0.z) / r.z);
  }
  if (len < 0.5) {
    return vec4(0.0);
  }
  vec3 p1 = p0 + r * len;
  vec4 h0 = gbufferProjection * vec4(p0, 1.0);
  vec4 h1 = gbufferProjection * vec4(p1, 1.0);
  float k0 = 1.0 / h0.w;
  float k1 = 1.0 / h1.w;
  vec2 s0 = h0.xy * (k0 * 0.5) + 0.5;
  vec2 s1 = h1.xy * (k1 * 0.5) + 0.5;

  float prev_f = 0.0;
  float prev_z = -p0.z;
  float hit_f = -1.0;
  for (int i = 0; i < SSR_STEPS; i++) {
    float u = (float(i) + jit) / float(SSR_STEPS);
    float f = max(u * u, 0.003);
    vec2 s = mix(s0, s1, f);
    if (s.x <= 0.0 || s.y <= 0.0 || s.x >= 1.0 || s.y >= 1.0) {
      break;
    }
    float ray_z = 1.0 / mix(k0, k1, f);
    ivec2 q = ivec2(s * res);
    float d = texelFetch(depthtex1, q, 0).r;
    if (d < 1.0) {
      float scene_z = -view_pos_from_depth((vec2(q) + 0.5) / res, d).z;
      float diff = ray_z - scene_z;
      float tol = max(0.3, abs(ray_z - prev_z) * 1.2 + 0.04 * ray_z);
      if (diff > 0.0 && diff < tol) {
        hit_f = f;
#if REFLECTIONS >= 2
        float lo = prev_f;
        float hi = f;
        for (int j = 0; j < 4; j++) {
          float mid = 0.5 * (lo + hi);
          vec2 sm = mix(s0, s1, mid);
          ivec2 qm = ivec2(sm * res);
          float dm = texelFetch(depthtex1, qm, 0).r;
          float zm = -view_pos_from_depth((vec2(qm) + 0.5) / res, dm).z;
          if (dm < 1.0 && 1.0 / mix(k0, k1, mid) > zm) {
            hi = mid;
          } else {
            lo = mid;
          }
        }
        hit_f = hi;
#endif
        break;
      }
    }
    prev_f = f;
    prev_z = ray_z;
  }
  if (hit_f < 0.0) {
    return vec4(0.0);
  }
  vec2 sh = mix(s0, s1, hit_f);
  ivec2 qh = clamp(ivec2(sh * res), ivec2(0), ivec2(res) - 1);
  if (texelFetch(depthtex0, qh, 0).r < texelFetch(depthtex1, qh, 0).r - 0.00001) {
    return vec4(0.0);
  }
#if HAND_OPAQUE_FIX
  if (water_hand_px(qh)) {
    return vec4(0.0);
  }
#endif
  ivec2 lim = ivec2(res) - 1;
  vec3 c = texelFetch(colortex0, qh, 0).rgb * 0.4;
  c += texelFetch(colortex0, clamp(qh + ivec2(2, 0), ivec2(0), lim), 0).rgb * 0.15;
  c += texelFetch(colortex0, clamp(qh - ivec2(2, 0), ivec2(0), lim), 0).rgb * 0.15;
  c += texelFetch(colortex0, clamp(qh + ivec2(0, 2), ivec2(0), lim), 0).rgb * 0.15;
  c += texelFetch(colortex0, clamp(qh - ivec2(0, 2), ivec2(0), lim), 0).rgb * 0.15;
  float edge = min(min(sh.x, sh.y), min(1.0 - sh.x, 1.0 - sh.y));
  float conf = smoothstep(0.0, 0.12, edge) * (1.0 - smoothstep(0.6, 1.0, hit_f));
  return vec4(c, conf);
}

#if REFLECT_EDGE_SOFT
// Soft variant of the sky read. The binary tap test (sky or near geometry) makes a hard line where the reflected
// direction crosses a silhouette, and the wave normals bend that line into a wavy edge. Five vertical taps, spread by spread
// (a fraction of the screen height that grows with the wave slope and the Fresnel weight) and shifted by the noise jit, turn
// the line into a ramp that the temporal filter smooths. The weight also fades in over the view angle where the reflected
// direction leaves the screen plane, not at a fixed cutoff.
vec4 ssr_sky_soft(vec3 rv, float rough, vec3 sky0, float spread, float jit) {
  float fwd = smoothstep(0.02, 0.14, -rv.z);
  if (fwd <= 0.0) {
    return vec4(0.0);
  }
  vec4 hp = gbufferProjection * vec4(rv, 0.0);
  vec2 s = hp.xy / hp.w * 0.5 + 0.5;
  float edge = smoothstep(0.0, 0.12, min(min(s.x, 1.0 - s.x), min(s.y, 1.0 - s.y))) * fwd;
  if (edge <= 0.0) {
    return vec4(0.0);
  }
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 lim = ivec2(res) - 1;
  float rad = max(rough * 0.06, spread) * viewHeight * mix(0.6, 1.4, jit);
  vec3 acc = vec3(0.0);
  for (int i = 0; i < 5; i++) {
    float oy = (i == 0) ? 0.0 : (((i & 1) == 1) ? 1.0 : -1.0) * float((i + 1) / 2) * rad;
    float wt = (i == 0) ? 0.3 : ((i < 3) ? 0.2 : 0.15);
    vec2 sp = s * res + vec2(0.0, oy);
    ivec2 q = clamp(ivec2(sp), ivec2(0), lim);
    float d = texelFetch(depthtex1, q, 0).r;
    float ok = 0.0;
    if (sp.y >= 0.0 && sp.y < res.y) {
      if (d >= 1.0) {
        ok = 1.0;
      } else if (texelFetch(depthtex0, q, 0).r >= d - 0.00001) {
        ok = step(100.0, length(view_pos_from_depth((vec2(q) + 0.5) / res, d)));
      }
    }
    vec3 c = water_soft_luma(texelFetch(colortex0, q, 0).rgb, SSR_HDR_CAP);
    acc += mix(sky0, c, ok) * wt;
  }
  return vec4(acc, edge);
}
#endif

#if REFLECT_SKY_FIX
// Sky and very distant scene along the reflected view space direction rv, read from the shaded colortex0 at the screen
// position where that direction is seen. Three taps in a vertical line, spread by the roughness, so a failed tap cannot
// smear the image sideways. A tap on near geometry takes the sky direction map color sky0 instead of being dropped, so
// the weights stay fixed. Taps are capped with water_soft_luma. The weight w fades over 12 percent at the screen edges,
// the same as the march.
vec4 ssr_sky(vec3 rv, float rough, vec3 sky0) {
  if (rv.z > -0.02) {
    return vec4(0.0);
  }
  vec4 hp = gbufferProjection * vec4(rv, 0.0);
  vec2 s = hp.xy / hp.w * 0.5 + 0.5;
  float edge = smoothstep(0.0, 0.12, min(min(s.x, 1.0 - s.x), min(s.y, 1.0 - s.y)));
  if (edge <= 0.0) {
    return vec4(0.0);
  }
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 lim = ivec2(res) - 1;
  float rad = rough * 0.12 * viewHeight;
  vec3 acc = vec3(0.0);
  for (int i = 0; i < 3; i++) {
    float oy = (i == 0) ? 0.0 : ((i == 1) ? rad : -rad);
    float wt = (i == 0) ? 0.4 : 0.3;
    vec2 sp = s * res + vec2(0.0, oy);
    ivec2 q = clamp(ivec2(sp), ivec2(0), lim);
    float d = texelFetch(depthtex1, q, 0).r;
    float ok = 0.0;
    if (sp.y >= 0.0 && sp.y < res.y) {
      if (d >= 1.0) {
        ok = 1.0;
      } else if (texelFetch(depthtex0, q, 0).r >= d - 0.00001) {
        ok = step(100.0, length(view_pos_from_depth((vec2(q) + 0.5) / res, d)));
      }
    }
    vec3 c = water_soft_luma(texelFetch(colortex0, q, 0).rgb, SSR_HDR_CAP);
    acc += mix(sky0, c, ok) * wt;
  }
  return vec4(acc, edge);
}
#else
// Sky and very distant scene along the reflected view space direction rv, read from the shaded colortex0 (sky, clouds,
// sun, horizon haze) at the screen position where that direction is seen. Three taps, spread by the roughness; taps on
// near geometry are dropped. Returns the color in xyz and a 0 to 1 weight in w that fades over 10 percent at the edges.
// Where the weight is low, ssr_water uses the sky direction map instead.
vec4 ssr_sky(vec3 rv, float rough) {
  if (rv.z > -0.02) {
    return vec4(0.0);
  }
  vec4 hp = gbufferProjection * vec4(rv, 0.0);
  vec2 s = hp.xy / hp.w * 0.5 + 0.5;
  float edge = smoothstep(0.0, 0.1, min(min(s.x, 1.0 - s.x), s.y)) * (1.0 - smoothstep(0.9, 1.0, s.y));
  if (edge <= 0.0) {
    return vec4(0.0);
  }
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 lim = ivec2(res) - 1;
  float rad = rough * 0.12 * viewHeight;
  vec3 acc = vec3(0.0);
  float wsum = 0.0;
  for (int i = 0; i < 3; i++) {
    vec2 o = (i == 0) ? vec2(0.0) : ((i == 1) ? vec2(1.0, 0.6) : vec2(-1.0, -0.6)) * rad;
    float wt = (i == 0) ? 0.4 : 0.3;
    ivec2 q = clamp(ivec2(s * res + o), ivec2(0), lim);
    float d = texelFetch(depthtex1, q, 0).r;
    float ok = 0.0;
    if (d >= 1.0) {
      ok = 1.0;
    } else if (texelFetch(depthtex0, q, 0).r >= d - 0.00001) {
      ok = step(100.0, length(view_pos_from_depth((vec2(q) + 0.5) / res, d)));
    }
    acc += texelFetch(colortex0, q, 0).rgb * (wt * ok);
    wsum += wt * ok;
  }
  return vec4(acc / max(wsum, 0.0001), wsum * edge);
}
#endif

// Extra premultiplied color for a water pixel: the sky reflection part of the water color (weight pk.b) is moved toward
// what the reflected ray sees. Order: geometry found by the march, then the screen read of the sky or distant scene at
// the reflected direction, weighted over the sky direction map, which holds sky and clouds for every direction. pk is the colortex11 texel and t_rgb the water color from the translucent pass.
vec3 ssr_water(ivec2 px, vec4 pk, vec3 t_rgb) {
  float w = pk.b;
  if (w < 0.004 || isEyeInWater != 0) {
    return vec3(0.0);
  }
#if REFLECTIONS < 2
  // Standard: where the Fresnel weight is under 0.05 (steep views) the sky map already in the water color is kept, and
  // the correction fades in up to 0.12.
  float ssr_gate = smoothstep(0.05, 0.12, w);
  if (ssr_gate <= 0.0) {
    return vec3(0.0);
  }
#else
  const float ssr_gate = 1.0;
#endif
  vec2 res = vec2(viewWidth, viewHeight);
  float d0 = texelFetch(depthtex0, px, 0).r;
  if (d0 >= 1.0) {
    return vec3(0.0);
  }
  vec3 vp = view_pos_from_depth((vec2(px) + 0.5) / res, d0);
  float dist = length(vp);
  float fade_sky = far_fade(dist, 300.0, 700.0);
  // The LOD water has no direction map and no screen reflection: the correction fades out with water_lod_k (full up to 70 blocks, gone at 170), the curve the water layer uses.
  float lod_w = 1.0 - water_lod_k(dist);
  if (fade_sky <= 0.001) {
    return vec3(0.0);
  }
  vec3 dw = view_dir_to_world(vp / dist);
  vec2 sl = pk.rg - 0.5;
  vec3 nw = normalize(vec3(-sl.x, 1.0, -sl.y));
  float rough = water_rough(nw, water_rough_floor(dist, dw.y));
  vec3 rd = water_reflect_dir(dw, nw);
  vec3 rv = mat3(gbufferModelView) * rd;
  vec3 sky0 = skymap_sample(rd, rough);

  float cg = 0.0;
  vec3 hit = vec3(0.0);
  float fade = far_fade(dist, 90.0, 220.0) * lod_w;
#if WATER_GRAZING_FIX >= 2
  fade *= smoothstep(0.01, 0.04, abs(dw.y));
#endif
  float rk = 1.0 - smoothstep(0.2, 0.5, rough);
  if (fade > 0.001 && rk > 0.001) {
#if TAA_ENABLED
    float jit = blue(px, frameCounter);
#else
    float jit = blue(px, 0);
#endif
    vec4 h = ssr_trace(vp, rv, jit);
    cg = h.a * rk * fade;
    hit = water_soft_luma(h.rgb, SSR_HDR_CAP);
  }

  vec3 sky_r = sky0;
  if (cg < 0.999) {
#if REFLECT_EDGE_SOFT
#if TAA_ENABLED
    float jit_s = blue(px, frameCounter + 7);
#else
    float jit_s = blue(px, 0);
#endif
    float soft_spread = (0.006 + 0.018 * saturate(length(sl) / 0.15)) * mix(0.7, 1.3, saturate(w));
    vec4 sk = ssr_sky_soft(rv, rough, sky0, soft_spread, jit_s);
    sky_r = mix(sky0, sk.rgb, sk.a * fade);
#elif REFLECT_SKY_FIX
    vec4 sk = ssr_sky(rv, rough, sky0);
    sky_r = mix(sky0, sk.rgb, sk.a * fade);
#else
    vec4 sk = ssr_sky(rv, rough);
    vec3 sc = water_soft_luma(sk.rgb, SSR_HDR_CAP);
    sky_r = mix(sky0, sc, sk.a);
#endif
  }
  sky_r = mix(sky0, sky_r, fade_sky);
  vec3 refl = mix(sky_r, hit, cg);
  return max(w * ssr_gate * lod_w * (refl - sky0), -t_rgb);
}

#endif

#endif

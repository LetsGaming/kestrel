#ifndef INCLUDE_LABPBR
#define INCLUDE_LABPBR 1

#include "/include/math.glsl"
#include "/include/gbuffer.glsl"

// labPBR 1.3 reader. Only compiled when COMPAT_LABPBR is 1.
// _n texture: rg normal xy, b ambient occlusion, a height. _s texture: r perceptual smoothness, g F0 (230 to 255
// metals), b porosity or sss, a emission (255 means none).
// gbuffer storage: smoothness in 4 bits (material 0 to 15, see encode_gbuffer), metal as GB_FLAG_METAL, strong
// emission as GB_FLAG_EMISSIVE.

#define LABPBR_EMISSION_MIN 0.12
#define LABPBR_PI 3.14159265

#if defined(GBUF_LABPBR) && defined(STAGE_FRAGMENT)

// Call before any discard: it uses screen space derivatives. labPBR normal maps are DirectX style (green points down),
// so B points toward increasing v.
mat3 labpbr_tbn(vec3 n, vec3 rel, vec2 uv) {
  vec3 dp1 = dFdx(rel);
  vec3 dp2 = dFdy(rel);
  vec2 du1 = dFdx(uv);
  vec2 du2 = dFdy(uv);
  vec3 dp2perp = cross(dp2, n);
  vec3 dp1perp = cross(n, dp1);
  vec3 t = dp2perp * du1.x + dp1perp * du2.x;
  vec3 b = dp2perp * du1.y + dp1perp * du2.y;
  float inv_max = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-12));
  return mat3(t * inv_max, b * inv_max, n);
}

// Missing textures give a flat normal or zero data: both are skipped, so vanilla pixels stay untouched.
void labpbr_apply(vec4 nt, vec4 st, mat3 tbn, inout vec3 n, inout vec3 albedo, out int material, inout int flags) {
  material = 0;
  vec2 xy = nt.xy * 2.0 - 1.0;
  float len2 = dot(xy, xy);
  if (nt.b > 0.02 && len2 > 0.0004 && len2 <= 1.01) {
    vec3 tn = vec3(xy, sqrt(max(1.0 - len2, 0.0)));
    n = safe_normalize(tbn * tn, n);
  }
  if (nt.b > 0.02) {
    albedo *= mix(1.0, nt.b, 0.8);
  }
  if (max(st.r, max(st.g, st.b)) > 0.002) {
    material = int(clamp(st.r, 0.0, 1.0) * 15.0 + 0.5);
    if (st.g * 255.0 >= 229.5) {
      flags |= GB_FLAG_METAL;
    }
    float e = st.a * 255.0 < 254.5 ? st.a * 255.0 / 254.0 : 0.0;
    if (e > LABPBR_EMISSION_MIN) {
      flags |= GB_FLAG_EMISSIVE;
    }
  }
}

#endif

#ifdef LABPBR_LIGHTING

// Cheap GGX for the sun and one sky reflection tap. lit is the result of light_surface, dir the camera to surface
// direction, albedo is linear. Surfaces without material data and without metal flag pass through.
vec3 labpbr_shade(vec3 lit, vec3 albedo, vec3 n, vec3 dir, vec2 lm, int material, int flags, float sun_vis) {
  bool metal = (flags & GB_FLAG_METAL) != 0;
  if (material == 0 && !metal) {
    return lit;
  }
  float smooth_v = max(float(material) / 15.0, 0.05);
  float rough = max(1.0 - smooth_v, 0.045);
  float a = rough * rough;
  float a2 = a * a;
  vec3 v = -dir;
  float ndv = max(dot(n, v), 0.001);
  vec3 f0 = metal ? albedo : vec3(0.04);
  vec3 l = light_direction();
  vec3 h = safe_normalize(l + v, n);
  float ndl = max(dot(n, l), 0.0);
  float ndh = max(dot(n, h), 0.0);
  float ldh = max(dot(l, h), 0.0);
  float dd = ndh * ndh * (a2 - 1.0) + 1.0;
  float d = a2 / (LABPBR_PI * dd * dd);
  vec3 fr = f0 + (1.0 - f0) * pow(saturate(1.0 - ldh), 5.0);
  float brdf = min(d * 0.25 / max(ldh * ldh, 0.1), 30.0);
  vec3 sun_spec = light_color() * fr * (brdf * ndl * sun_vis);
  vec3 r = normalize(mix(reflect(dir, n), n, rough * rough));
  vec3 fenv = f0 + (max(vec3(1.0 - rough), f0) - f0) * pow(saturate(1.0 - ndv), 5.0);
  vec3 sky_spec = sky_radiance(r) * fenv * (lm.y * lm.y);
  return lit * (metal ? 0.25 : 1.0) + sun_spec + sky_spec;
}

#endif

#endif

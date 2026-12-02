#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/post/taa.glsl"
#include "/include/math.glsl"
#include "/include/color.glsl"
#include "/include/noise.glsl"
#include "/include/sky/cloud_wind.glsl"
#include "/include/sky/fog.glsl"

#ifdef STAGE_VERTEX

#include "/include/lighting/ambient.glsl"

in vec3 vaPosition;
in vec4 vaColor;
in vec2 vaUV0;
in ivec2 vaUV2;

out vec2 v_uv;
out vec4 v_color;
out vec3 v_rel;
out vec2 v_key;
// Light and haze are smooth over the 15 blocks where weather shows, so they are computed once per vertex. The haze is
// affine in the colour: haze(c) = v_haze_add + c * v_haze_mul.
out vec3 v_light;
out vec3 v_haze_mul;
out vec3 v_haze_add;

// Streaks lean along the cloud drift (sky/cloud_wind.glsl). Clouds move against it, so a drop higher up sits upwind of
// the drop below it.
void main() {
  vec3 pos = vaPosition + chunkOffset;
  vec3 rel = (gbufferModelViewInverse * (modelViewMatrix * vec4(pos, 1.0))).xyz;
  v_key = rel.xz + cameraPosition.xz;
  float lean = 0.16 + 0.14 * rainStrength;
#if RAIN_STYLE == 1
  lean *= 0.85 + 0.3 * hash12(ivec2(floor(v_key)));
#endif
  rel.xz += CLOUD_WIND_UPWIND * (lean * rel.y);
  gl_Position = projectionMatrix * (gbufferModelView * vec4(rel, 1.0));
  gl_Position.xy += taa_jitter_ndc() * gl_Position.w;
  v_uv = vaUV0;
  vec2 lm = clamp(vec2(vaUV2) / 240.0, 0.0, 1.0);
  v_color = vaColor;
  v_rel = rel;
  v_light = sky_ambient(vec3(0.0, 1.0, 0.0), lm.y) * 1.6 + vec3(1.0, 0.62, 0.32) * (0.5 * lm.x * lm.x * lm.x);
  float dist = length(rel);
  vec3 dir = rel / max(dist, 0.0001);
  v_haze_add = fog_world(vec3(0.0), dist, dir);
  v_haze_mul = fog_world(vec3(1.0), dist, dir) - v_haze_add;
}

#else

uniform sampler2D gtexture;

in vec2 v_uv;
in vec4 v_color;
in vec3 v_rel;
in vec2 v_key;
in vec3 v_light;
in vec3 v_haze_mul;
in vec3 v_haze_add;

layout(location = 0) out vec4 out_c3;

#if RAIN_STYLE == 1
// Rain and snow come through this one program with no uniform that tells them apart. The vanilla snow texels are white and
// the vanilla rain texels are blue.
bool snow_texel(vec4 c) {
  return c.a > 0.0 && c.b - c.r < 0.15 * c.b;
}
#endif

void main() {
#if RAIN_STYLE == 1
  ivec2 cell = ivec2(floor(v_key));
  float h_len = hash12(cell + ivec2(17, 5));
  float h_wid = hash12(cell + ivec2(-31, 11));
  float h_br = hash12(cell + ivec2(7, -23));
  float h_keep = hash12(cell + ivec2(53, 41));
  // Snow keeps its flakes as they are. Where only the stretched lookup meets a flake, nothing is drawn.
  vec4 plain = texture(gtexture, v_uv);
  vec4 tex = texture(gtexture, vec2(v_uv.x, v_uv.y / mix(0.6, 1.4, h_len)));
  bool snow = snow_texel(plain);
  if (snow) {
    tex = plain;
  } else if (snow_texel(tex)) {
    tex.a = 0.0;
  } else {
    float lo = mix(0.3, 0.12, (mix(0.45, 0.9, h_wid) - 0.45) / 0.45);
    tex.a *= smoothstep(lo, lo + 0.35, tex.a) * mix(0.7, 1.0, h_br);
  }
#else
  vec4 tex = texture(gtexture, v_uv);
#endif
  float alpha = tex.a * v_color.a;
  float dist = length(v_rel);
#if RAIN_STYLE == 1
  float thin = snow ? 0.0 : 0.6 * smoothstep(4.0, 14.0, dist);
  alpha *= clamp((h_keep - thin) * 6.0 + 1.0, 0.0, 1.0);
#endif
  alpha *= smoothstep(0.4, 1.6, dist) * far_fade(dist, 8.0, 15.0);
  if (alpha < 0.004) {
    discard;
  }
  vec3 lit = srgb_to_linear(tex.rgb * v_color.rgb) * v_light;
  lit = effect_fog(v_haze_add + lit * v_haze_mul, dist);
  out_c3 = vec4(hdr_safe(lit * alpha), alpha);
}

#endif

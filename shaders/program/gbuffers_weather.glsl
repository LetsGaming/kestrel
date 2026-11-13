#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/post/taa.glsl"
#include "/include/math.glsl"
#include "/include/color.glsl"
#include "/include/noise.glsl"

#ifdef STAGE_VERTEX

in vec3 vaPosition;
in vec4 vaColor;
in vec2 vaUV0;
in ivec2 vaUV2;

out vec2 v_uv;
out vec2 v_lm;
out vec4 v_color;
out vec3 v_rel;
out vec2 v_key;

// Streaks lean along the cloud drift. Same wind vector as cloud_wind() in sky/clouds.glsl (3.0, 1.1 blocks per
// second). Clouds move against that vector, so a drop higher up sits upwind of the drop below it.
const vec2 WEATHER_UPWIND = vec2(0.93888, 0.34426);

void main() {
  vec3 pos = vaPosition + chunkOffset;
  vec3 rel = (gbufferModelViewInverse * (modelViewMatrix * vec4(pos, 1.0))).xyz;
  v_key = rel.xz + cameraPosition.xz;
  float lean = 0.16 + 0.14 * rainStrength;
#if RAIN_STYLE == 1
  lean *= 0.85 + 0.3 * hash12(ivec2(floor(v_key)));
#endif
  rel.xz += WEATHER_UPWIND * (lean * rel.y);
  gl_Position = projectionMatrix * (gbufferModelView * vec4(rel, 1.0));
  gl_Position.xy += taa_jitter_ndc() * gl_Position.w;
  v_uv = vaUV0;
  v_lm = clamp(vec2(vaUV2) / 240.0, 0.0, 1.0);
  v_color = vaColor;
  v_rel = rel;
}

#else

#if !TAA_ENABLED
#define frameCounter 0
#endif
#include "/include/lighting/ambient.glsl"
#include "/include/sky/fog.glsl"

uniform sampler2D gtexture;

in vec2 v_uv;
in vec2 v_lm;
in vec4 v_color;
in vec3 v_rel;
in vec2 v_key;

layout(location = 0) out vec4 out_c3;

void main() {
#if RAIN_STYLE == 1
  ivec2 cell = ivec2(floor(v_key));
  float h_len = hash12(cell + ivec2(17, 5));
  float h_wid = hash12(cell + ivec2(-31, 11));
  float h_br = hash12(cell + ivec2(7, -23));
  float h_keep = hash12(cell + ivec2(53, 41));
  vec4 tex = texture(gtexture, vec2(v_uv.x, v_uv.y / mix(0.6, 1.4, h_len)));
  float lo = mix(0.3, 0.12, (mix(0.45, 0.9, h_wid) - 0.45) / 0.45);
  tex.a *= smoothstep(lo, lo + 0.35, tex.a) * mix(0.7, 1.0, h_br);
#else
  vec4 tex = texture(gtexture, v_uv);
#endif
  float alpha = tex.a * v_color.a;
  float dist = length(v_rel);
#if RAIN_STYLE == 1
  float thin = 0.6 * smoothstep(4.0, 14.0, dist);
  alpha *= clamp((h_keep - thin) * 6.0 + 1.0, 0.0, 1.0);
#endif
  alpha *= smoothstep(0.4, 1.6, dist) * far_fade(dist, 8.0, 15.0);
  if (alpha < 0.004) {
    discard;
  }
  vec3 dir = v_rel / max(dist, 0.0001);
  vec3 amb = sky_ambient(vec3(0.0, 1.0, 0.0), v_lm.y) * 1.6;
  vec3 blk = vec3(1.0, 0.62, 0.32) * (0.5 * v_lm.x * v_lm.x * v_lm.x);
  vec3 lit = srgb_to_linear(tex.rgb * v_color.rgb) * (amb + blk);
  lit = fog_apply(lit, v_rel, dir);
  out_c3 = vec4(hdr_safe(lit * alpha), alpha);
}

#endif

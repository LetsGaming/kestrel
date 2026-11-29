#ifndef INCLUDE_VL
#define INCLUDE_VL 1

// Volumetric light: sun shafts and haze scattering. Include after settings.glsl and uniforms.glsl.
// The march pass (deferred3) defines VL_MARCH_PASS before this include and writes colortex10. The composite blend
// pass reads colortex10 through vl_upsample (rgb scatter, a capped view depth of the marched texel). Both gate on
// vl_gate(), so indoors the march writes zeros and the apply pass fetches nothing.

#include "/include/math.glsl"
#include "/include/post/post_uniforms.glsl"
#include "/include/space.glsl"
#include "/include/sky/sky.glsl"
#include "/include/noise.glsl"

#if VL_QUALITY > 0 && DIMENSION == 0 && !defined(LOD_PATH)
#define VL_ACTIVE 1
#endif

#define VL_MAX_DIST 96.0
#define VL_START 2.0
#if VL_QUALITY == 2
#define VL_DIV 2
#define VL_STEPS 12
#define VL_CLOUD_STRIDE 3
#else
#define VL_DIV 4
#define VL_STEPS 12
#define VL_CLOUD_STRIDE 2
#endif

// Mie extinction per block at sea level haze. The height profile mirrors fog_scatter: constant below y 62, then
// exponential with a 40 block scale height. The base value is about 20 times the physical haze so that shafts show.
#define VL_SIGMA 0.004
#define VL_BASE_Y 62.0
#define VL_SCALE_HEIGHT 40.0
#define VL_MIE_G 0.6
#define VL_ISO_MIX 0.3
#define VL_SHADOW_BIAS 0.75
#define VL_SOFT_CAP 0.5
// Extra haze at a low sun, per VL_TWILIGHT: none, reduced, the original 3x peak.
#if VL_TWILIGHT == 0
#define VL_TWILIGHT_BOOST 0.0
#elif VL_TWILIGHT == 2
#define VL_TWILIGHT_BOOST 2.0
#else
#define VL_TWILIGHT_BOOST 0.8
#endif
// Empty sky pixels carry no scene depth to anchor a shaft, so their light is capped and fades out with altitude.
#define VL_SKY_CAP 0.5

#ifdef VL_ACTIVE

float vl_depth_key(float view_z) {
  return min(view_z, VL_MAX_DIST);
}

// Zero when the effect cannot show: underwater or in lava, sun below the horizon (same cutoff where sun_weight
// starts), or an eye without sky light. The value is uniform over the frame, so branches on it are coherent.
float vl_gate() {
  if (isEyeInWater != 0 || sun_dir_world().y <= -0.02) {
    return 0.0;
  }
  return smoothstep(0.15, 0.45, float(eyeBrightnessSmooth.y) / 240.0);
}

#ifdef VL_MARCH_PASS

#include "/include/lighting/ambient.glsl"
#include "/include/sky/fog.glsl"
#include "/include/lighting/shadow.glsl"
#include "/include/sky/clouds.glsl"

// Share of sun light that passes the cloud layer above the sample. Stronger than the ground shadow so that gaps in
// the clouds show as shafts.
float vl_cloud_shadow(vec3 rel) {
  return cloud_shadow_at(rel, 0.85);
}

// Share of the sun that reaches a point in the air. Fades to zero toward the edge of the shadow map, so shafts
// end smoothly instead of switching to a fog prior.
float vl_shadow(vec3 rel) {
  vec3 sc = shadow_clip_pos(rel);
  float inside = far_fade(max(length(sc.xy), abs(sc.z)), SHADOW_FADE_A, SHADOW_FADE_B);
  if (inside <= 0.0) {
    return 0.0;
  }
  vec2 uv = shadow_distort(sc.xy) * 0.5 + 0.5;
  float z = sc.z * 0.5 + 0.5 - VL_SHADOW_BIAS * 0.5 * abs(shadowProjection[2][2]);
  return shadow_tap(uv, z) * inside;
}

// In-scattered sun light along a camera relative ray of world direction dir, from VL_START to t_end blocks.
// Log spaced segments, one jittered sample per segment. The offset inside each segment steps by the golden ratio
// per segment, so the taps of one ray are not correlated.
vec3 vl_march(vec3 dir, float t_end, float jit) {
  if (t_end <= VL_START + 0.5) {
    return vec3(0.0);
  }
  float c = dot(dir, light_direction());
  float g = mix(VL_MIE_G, 0.4, rainStrength);
  float phase = ((1.0 - VL_ISO_MIX) * fog_hg(c, g) + VL_ISO_MIX) * 0.0795775;
  float twilight = 1.0 - smoothstep(0.05, 0.45, sun_dir_world().y);
  float boost = VL_DENSITY * (1.0 + VL_TWILIGHT_BOOST * twilight + 0.5 * rainStrength);

  float k = pow(t_end / VL_START, 1.0 / float(VL_STEPS));
  float t = VL_START;
  float acc = 0.0;
  float trans = 1.0;
  float cloud_s = 1.0;
  for (int i = 0; i < VL_STEPS; i++) {
    float t_next = t * k;
    float seg = t_next - t;
    vec3 rel = dir * (t * pow(k, fract(jit + float(i) * 0.61803399)));
    float sigma = VL_SIGMA * boost * exp(-max(cameraPosition.y + rel.y - VL_BASE_Y, 0.0) / VL_SCALE_HEIGHT);
    if (i % VL_CLOUD_STRIDE == 0) {
      cloud_s = vl_cloud_shadow(rel);
    }
    acc += trans * sigma * seg * vl_shadow(rel) * cloud_s;
    trans *= exp(-sigma * seg);
    t = t_next;
  }
  return light_color() * (acc * phase);
}

#else

uniform sampler2D colortex10;

// Depth aware 4 tap upsample of colortex10 (rgb scatter, a capped view depth of the texel that was marched). The tap
// center moves by a blue noise offset of up to half a texel, which turns the texel grid into fine noise instead of bands.
// A tap marched deeper than this pixel is scaled by the squared depth ratio, so a thin pole in front of the sky does not
// inherit the shaft light of the whole ray behind it. The floor term favors the tap closest in depth when all disagree.
vec3 vl_upsample(ivec2 px) {
  vec2 res = vec2(viewWidth, viewHeight);
  float d = texelFetch(depthtex1, px, 0).r;
  float zf = VL_MAX_DIST;
  if (d < 1.0) {
    zf = vl_depth_key(-view_pos_from_depth((vec2(px) + 0.5) / res, d).z);
  }
  if (zf <= VL_START) {
    return vec3(0.0);
  }
  ivec2 hs = textureSize(colortex10, 0);
  int jf = TAA_ENABLED == 1 ? frameCounter : 0;
  vec2 jit = vec2(blue(px, jf), blue(px + ivec2(113, 71), jf)) - 0.5;
  vec2 p = (vec2(px) + 0.5) / res * vec2(hs) - 0.5 + jit * 0.9;
  ivec2 i0 = ivec2(floor(p));
  vec2 f = p - vec2(i0);
  vec3 sum = vec3(0.0);
  float wsum = 0.0;
  for (int k = 0; k < 4; k++) {
    ivec2 o = ivec2(k & 1, k >> 1);
    vec4 s = texelFetch(colortex10, clamp(i0 + o, ivec2(0), hs - 1), 0);
    float bw = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
    float rel = min(abs(s.a - zf) / (0.03 * zf + 0.1), 8.0);
    float w = bw * exp2(-rel * 3.0) + 0.002 * exp2(-rel);
    float deep = min(zf / max(s.a, 1.0), 1.0);
    sum += s.rgb * (w * deep * deep);
    wsum += w;
  }
  return sum / wsum;
}

#endif

#endif

#endif

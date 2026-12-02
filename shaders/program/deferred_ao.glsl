#include "/settings.glsl"
#include "/include/uniforms.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#define AO_PASS_WRITE
#include "/include/math.glsl"
#include "/include/gbuffer.glsl"
#include "/include/space.glsl"
#include "/include/post/taa.glsl"
#include "/include/noise.glsl"
#include "/include/lighting/ao.glsl"

layout(location = 0) out vec4 out_ao;

// The only reader of this buffer weights the result by the sky light, which the Nether and the End do not have, so only the
// Overworld runs the trace.
#if AO_QUALITY > 0 && DIMENSION == 0
#define AO_ACTIVE 1
#endif

#ifdef AO_ACTIVE

#define AO_HALF_PI 1.5707963
#define AO_TAPS_PER_SIDE (AO_QUALITY + 2)

// One GTAO style slice per pixel. Taps use the full size depth. The falloff to the low horizon is also the thickness
// heuristic: an occluder farther than the radius in front of the pixel, such as a thin leaf or fence, counts for nothing.
float ao_horizon(ivec2 px, vec2 off, vec3 vp, vec3 v, float radius, float bias, float hc, float low) {
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 sp = px + ivec2(floor(off + 0.5));
  if (any(lessThan(sp, ivec2(0))) || any(greaterThanEqual(sp, ivec2(res)))) {
    return hc;
  }
  float d = combined_depth(sp);
  if (d >= 1.0) {
    return hc;
  }
  vec3 delta = view_pos_from_depth(taa_unjitter_uv((vec2(sp) + 0.5) / res), d) - vp;
  float dl = max(length(delta), 1e-4);
  float shc = dot(delta, v) / dl - bias;
  float w = saturate((radius - dl) / (radius * 0.4));
  float c = mix(low, shc, w);
  if (c > hc && (gb_flags(texelFetch(colortex2, sp, 0).a) & GB_FLAG_FOLIAGE) != 0) {
    c = mix(hc, c, AO_FOLIAGE_OCCLUDER);
  }
  return max(hc, c);
}

float ao_trace(ivec2 px, vec3 vp, vec3 vn, float rot, float jit) {
  float dist = length(vp);
  vec3 v = -vp / dist;
  float radius = AO_RADIUS_NEAR + dist * AO_RADIUS_GROWTH;
  float rpix = clamp(radius * gbufferProjection[1][1] * 0.5 * viewHeight / -vp.z, 2.0, AO_MAX_PIXELS * viewHeight / AO_REF_HEIGHT);
  float bias = 0.02 + dist * 0.0001;

  float phi = rot * 3.14159265;
  vec2 dir = vec2(cos(phi), sin(phi));
  vec3 dir3 = vec3(dir, 0.0);
  vec3 ortho = dir3 - dot(dir3, v) * v;
  vec3 axis = normalize(cross(dir3, v) + vec3(0.0, 0.0, 1e-6));
  vec3 pn = vn - axis * dot(vn, axis);
  float pl = max(length(pn), 1e-4);
  float cosn = clamp(dot(pn, v) / pl, 0.0, 1.0);
  float n = (dot(ortho, pn) < 0.0 ? -1.0 : 1.0) * acos(cosn);

  float low0 = cos(n + AO_HALF_PI);
  float low1 = cos(n - AO_HALF_PI);
  float hc0 = low0;
  float hc1 = low1;
#if FAR_SHADE >= 2
  int taps = dist > AO_FADE_END ? 2 : AO_TAPS_PER_SIDE;
#else
  int taps = AO_TAPS_PER_SIDE;
#endif
  for (int i = 0; i < taps; i++) {
    float t = (float(i) + jit) / float(taps);
    vec2 off = dir * (1.5 + t * t * (rpix - 1.5));
    hc0 = ao_horizon(px, off, vp, v, radius, bias, hc0, low0);
    hc1 = ao_horizon(px, -off, vp, v, radius, bias, hc1, low1);
  }

  float h0 = -acos(clamp(hc1, -1.0, 1.0));
  float h1 = acos(clamp(hc0, -1.0, 1.0));
  h0 = n + clamp(h0 - n, -AO_HALF_PI, AO_HALF_PI);
  h1 = n + clamp(h1 - n, -AO_HALF_PI, AO_HALF_PI);
  float sn = sin(n);
  float arc0 = (cosn + 2.0 * h0 * sn - cos(2.0 * h0 - n)) * 0.25;
  float arc1 = (cosn + 2.0 * h1 * sn - cos(2.0 * h1 - n)) * 0.25;
  return saturate(pl * (arc0 + arc1));
}

#endif

// Half size target: this program covers colortex4 with one texel per 2x2 block of the full size depth.
void main() {
  float vis = 1.0;
  float z = AO_SKY_Z;
#ifdef AO_ACTIVE
  vec2 res = vec2(viewWidth, viewHeight);
  ivec2 hp = ivec2(gl_FragCoord.xy);
  ivec2 px = min(hp * 2, ivec2(res) - 1);
  float depth = combined_depth(px);
  if (depth < 1.0) {
    vec3 vp = view_pos_from_depth(taa_unjitter_uv((vec2(px) + 0.5) / res), depth);
    z = -vp.z;
    int flags = gb_flags(texelFetch(colortex2, px, 0).a);
    if (length(vp) < AO_REACH && (flags & (GB_FLAG_HAND | GB_FLAG_ENTITY)) == 0) {
      vec3 vn = mat3(gbufferModelView) * gb_normal(texelFetch(colortex1, px, 0));
      // 3x3 period pattern: the 3x3 filter window of the lit pass sees all nine slice angles and ray offsets once, so no
      // per pixel noise survives the filter. TAA adds a golden step per frame (the noise frame is 0 without TAA).
      int cell = (hp.x % 3) + 3 * (hp.y % 3);
      float rot = fract((float((cell * 4) % 9) + 0.5) / 9.0 + 0.61803398875 * float(noise_frame() % 1024));
      float jit = (float((cell * 7) % 9) + 0.5) / 9.0;
      vis = ao_trace(px, vp, vn, rot, jit);
    }
    if ((flags & GB_FLAG_FOLIAGE) != 0) {
      z = -z;
    }
  }
#endif
  out_ao = vec4(vis, z, 0.0, 0.0);
}

#endif

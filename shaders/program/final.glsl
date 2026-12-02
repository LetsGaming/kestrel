#include "/settings.glsl"
#include "/include/uniforms.glsl"
#include "/include/targets.glsl"

#ifdef STAGE_VERTEX

#include "/program/fullscreen.glsl"

#else

#include "/include/math.glsl"
#include "/include/noise.glsl"

layout(location = 0) out vec4 out_screen;

#if UW_WETLENS_EFF

float wl_hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float wl_noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(wl_hash(i), wl_hash(i + vec2(1.0, 0.0)), f.x), mix(wl_hash(i + vec2(0.0, 1.0)), wl_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How far the blobs slide while the lens dries, in noise units (4 per screen height). The slide follows the fade and not the
// clock: an absolute time times a changing fade moves the pattern by hundreds of units per second late in a session.
#define WL_SLIDE 3.0

// Water on the lens after the eye leaves the water: blobs of noise that slide down the screen and fade out as uwExit
// falls. Inside a blob the picture is zoomed a little around the center and blurred.
vec3 wet_lens(ivec2 px, vec3 base) {
  float wl = smoothstep(0.05, 0.8, uwExit);
  if (isEyeInWater == 1 || wl <= 0.0) {
    return base;
  }
  vec2 res = vec2(viewWidth, viewHeight);
  vec2 uv = (vec2(px) + 0.5) / res;
  vec2 q = uv * vec2(4.0 * res.x / res.y, 4.0);
  q.y += WL_SLIDE * (1.0 - wl);
  float n = 0.65 * wl_noise(q) + 0.35 * wl_noise(q * 2.7 + 11.0);
  float m = smoothstep(mix(0.75, 0.45, wl), mix(0.9, 0.65, wl), n) * wl;
  if (m <= 0.01) {
    return base;
  }
  vec2 off = (uv - 0.5) * (-0.03 * m);
  vec3 c = vec3(0.0);
  for (int i = 0; i < 4; i++) {
    vec2 o = vec2(i & 1, (i >> 1) & 1) * 2.0 - 1.0;
    ivec2 s = clamp(ivec2((uv + off) * res + o * (3.0 * m)), ivec2(0), ivec2(res) - 1);
#if TAA_ENABLED || AA_FXAA
    c += saturate(texelFetch(colortex3, s, 0).rgb);
#else
    c += texelFetch(colortex2, s, 0).rgb;
#endif
  }
  return mix(base, c * 0.25, saturate(m * 1.5));
}
#endif

void main() {
  ivec2 px = ivec2(gl_FragCoord.xy);
#if TAA_ENABLED || AA_FXAA
  vec3 shown = texelFetch(colortex3, px, 0).rgb;
  shown = saturate(shown);
#if UW_WETLENS_EFF
  shown = wet_lens(px, shown);
#endif
#if TAA_ENABLED
  // The history averages the dither of the grade away, and the screen holds 8 bits.
  shown += dither_tpdf(px, frameCounter) / 255.0;
#endif
  out_screen = vec4(shown, 1.0);
#else
  vec3 shown = texelFetch(colortex2, px, 0).rgb;
#if UW_WETLENS_EFF
  shown = wet_lens(px, shown);
#endif
  out_screen = vec4(shown, 1.0);
#endif
}

#endif

#ifndef INCLUDE_BLOOM
#define INCLUDE_BLOOM 1

#include "/include/math.glsl"

#if defined(STAGE_FRAGMENT) && defined(PASS_SCREEN)
uniform sampler2D colortex6;
uniform sampler2D colortex7;
uniform sampler2D colortex8;
#endif

// Levels at 1/2, 1/8 and 1/32 of the frame. Each step is a tent shaped downsample (see bloom_down) centered on the output
// texel.
#define BLOOM_RATIO_1 2
#define BLOOM_W0 0.40
#define BLOOM_W1 0.35
#define BLOOM_W2 0.25

// Nether tier 2: bloom as haze. Wider mips carry more of the weight, the gain grows with distance, and the effective
// intensity has a floor so LOW and LEAN (bloom off) still get the lava glow in the air.
#if DIMENSION == -1 && NETHER_ATMOSPHERE >= 2
#define NETHER_HAZE_BLOOM 1
#undef BLOOM_W0
#undef BLOOM_W1
#undef BLOOM_W2
#define BLOOM_W0 0.20
#define BLOOM_W1 0.40
#define BLOOM_W2 0.40
#define BLOOM_I (max(BLOOM_INTENSITY, 0.45) * 2.2 * NETHER_INTENSITY)
#define BLOOM_TINT vec3(1.0, 0.74, 0.48)
#else
#define BLOOM_I BLOOM_INTENSITY
#endif

// Soft knee in exposed units: only light above about 1.0 glows, so ordinary sunlit surfaces never bloom.
#define BLOOM_KNEE_START 1.0
#define BLOOM_KNEE_WIDTH 0.5
#define BLOOM_FIREFLY_CAP 24.0
#if EMITTER_GLOW == 2
#define BLOOM_EMISSIVE_BOOST 1.5
#define BLOOM_BOOST_LO 1.2
#define BLOOM_BOOST_HI 4.0
#elif EMITTER_GLOW == 1
#define BLOOM_EMISSIVE_BOOST 1.0
#define BLOOM_BOOST_LO 1.2
#define BLOOM_BOOST_HI 4.0
#else
#define BLOOM_EMISSIVE_BOOST 0.5
#define BLOOM_BOOST_LO 1.5
#define BLOOM_BOOST_HI 5.0
#endif

// 1 where the pixel is covered by water (set by the first bloom pass): the emitter boost is off and the source is
// capped, so a bright base seen through a pond or an aquarium does not turn into a white blotch.
float bloom_water_k = 0.0;
#define BLOOM_WATER_CAP 2.0

// Nether tier 2: 0 near, 1 beyond about 160 blocks, and 0 on void pixels. The first pass sets it at every tap.
float bloom_dist_k = 0.0;

vec3 bloom_prefilter(vec3 c) {
  float br = max(max(c.r, c.g), c.b);
  if (bloom_water_k > 0.0) {
    c *= min(1.0, mix(BLOOM_FIREFLY_CAP, BLOOM_WATER_CAP, bloom_water_k) / max(br, 1e-4));
    br = max(max(c.r, c.g), c.b);
  }
  if (br > BLOOM_FIREFLY_CAP) {
    c *= BLOOM_FIREFLY_CAP / br;
    br = BLOOM_FIREFLY_CAP;
  }
#ifdef NETHER_HAZE_BLOOM
  // Far peaks are capped: animated lava flickers most where it is small and far, and the cap keeps that out of the halo.
  float peak_cap = mix(BLOOM_FIREFLY_CAP, 5.0, bloom_dist_k);
  if (br > peak_cap) {
    c *= peak_cap / br;
    br = peak_cap;
  }
  // Molten hue (red over green over blue) starts to glow at 70 percent of the knee, so lava glows and lava lit rock does not.
  float gr = c.g + 0.02;
  float molten = smoothstep(1.1, 1.6, c.r / gr) * (1.0 - smoothstep(0.85, 1.0, c.b / gr));
  float knee = BLOOM_KNEE_START * mix(1.0, 0.55, molten);
#else
  float knee = BLOOM_KNEE_START;
#endif
  float soft = clamp(br - knee + BLOOM_KNEE_WIDTH, 0.0, 2.0 * BLOOM_KNEE_WIDTH);
  soft = soft * soft / (4.0 * BLOOM_KNEE_WIDTH);
  float k = max(soft, br - knee) / max(br, 1e-4);
  k *= 1.0 + BLOOM_EMISSIVE_BOOST * smoothstep(BLOOM_BOOST_LO, BLOOM_BOOST_HI, br) * (1.0 - bloom_water_k);
#ifdef NETHER_HAZE_BLOOM
  k *= 1.0 + 1.2 * bloom_dist_k;
#endif
  return c * k;
}

#if defined(PASS_SCREEN) && defined(NETHER_HAZE_BLOOM)
// Nether: a light source near the player stays crisp and only far light glows. The depth is read at every tap, so a soft
// texel next to a near lamp or a near lava edge cannot collect it into a ring. Between BLOOM_NEAR_START and BLOOM_NEAR_END
// blocks the source feeds the halo from BLOOM_NEAR_FLOOR up to full strength. bloom_dist_k follows the tap as well.
#define BLOOM_NEAR_START 10.0
#define BLOOM_NEAR_END 80.0
#define BLOOM_NEAR_FLOOR 0.05
#endif
vec3 bloom_tap(sampler2D src, vec2 uv, float prefilter_gain) {
  vec3 s = texture(src, uv).rgb;
  if (prefilter_gain <= 0.0) {
    return s;
  }
#if defined(PASS_SCREEN) && defined(NETHER_HAZE_BLOOM)
  float d = texture(depthtex0, uv).r;
  if (d < 1.0) {
    vec4 p = gbufferProjectionInverse * vec4(0.0, 0.0, d * 2.0 - 1.0, 1.0);
    float dist = -p.z / p.w;
    bloom_dist_k = smoothstep(24.0, 160.0, dist);
    s *= mix(BLOOM_NEAR_FLOOR, 1.0, smoothstep(BLOOM_NEAR_START, BLOOM_NEAR_END, dist));
  } else {
    bloom_dist_k = 0.0;
  }
#endif
  return bloom_prefilter(s * prefilter_gain);
}

// Tent shaped downsample. ratio 2: the 13 tap pattern (four corner taps and nine texel taps) over 4 by 4 output texels.
// ratio 4: 16 bilinear taps on texel corners with binomial weights 1 3 3 1 per axis, a smooth bell over 8 by 8 source
// texels. Neither has the hard edge of a box, so halos stay round.
vec3 bloom_down(sampler2D src, vec2 frag, int ratio, float prefilter_gain) {
  vec2 texel = 1.0 / vec2(textureSize(src, 0));
  vec2 uv = frag * float(ratio) * texel;
  vec3 sum = vec3(0.0);
  if (ratio == 2) {
    for (int j = -1; j <= 1; j += 2) {
      for (int i = -1; i <= 1; i += 2) {
        sum += bloom_tap(src, uv + vec2(float(i), float(j)) * texel, prefilter_gain) * 0.125;
      }
    }
    for (int j = -1; j <= 1; j++) {
      for (int i = -1; i <= 1; i++) {
        float w = ((i == 0) ? 2.0 : 1.0) * ((j == 0) ? 2.0 : 1.0) * 0.03125;
        sum += bloom_tap(src, uv + vec2(float(2 * i), float(2 * j)) * texel, prefilter_gain) * w;
      }
    }
    return sum;
  }
  for (int j = 0; j < 4; j++) {
    float wy = (j == 0 || j == 3) ? 1.0 : 3.0;
    for (int i = 0; i < 4; i++) {
      float wx = (i == 0 || i == 3) ? 1.0 : 3.0;
      vec2 o = vec2(float(2 * i - 3), float(2 * j - 3)) * texel;
      sum += bloom_tap(src, uv + o, prefilter_gain) * (wx * wy * 0.015625);
    }
  }
  return sum;
}

// 3 by 3 tent of bilinear taps one texel apart (weights 1 2 1 per axis), so a coarse level shows neither blocks nor a
// square footprint. That tent is four texel weights per axis, (1 - f, 2 - f, 1 + f, f) / 4 with f the fraction of the sample
// position, and two bilinear taps read them as two pairs: one at the first pair of texels, one at the second. 4 taps, not 9.
vec3 bloom_up(sampler2D lvl, vec2 uv) {
  vec2 size = vec2(textureSize(lvl, 0));
  vec2 pf = uv * size - 0.5;
  vec2 m = floor(pf);
  vec2 f = pf - m;
  vec2 wa = (3.0 - 2.0 * f) * 0.25;
  vec2 wb = (1.0 + 2.0 * f) * 0.25;
  vec2 pa = (m - 0.5 + (2.0 - f) / (3.0 - 2.0 * f)) / size;
  vec2 pb = (m + 1.5 + f / (1.0 + 2.0 * f)) / size;
  return texture(lvl, vec2(pa.x, pa.y)).rgb * (wa.x * wa.y)
       + texture(lvl, vec2(pb.x, pa.y)).rgb * (wb.x * wa.y)
       + texture(lvl, vec2(pa.x, pb.y)).rgb * (wa.x * wb.y)
       + texture(lvl, vec2(pb.x, pb.y)).rgb * (wb.x * wb.y);
}

// A level texel covers exactly 2, 8 or 32 screen pixels. Where the view size is not a multiple of that, the level ends short of
// the screen edge, so the screen uv is not its uv.
vec3 bloom_level(sampler2D lvl, vec2 screen_px, float texel_px) {
  return bloom_up(lvl, screen_px / (texel_px * vec2(textureSize(lvl, 0))));
}

vec3 bloom_gather(vec2 uv) {
  vec2 screen_px = uv * vec2(viewWidth, viewHeight);
  vec3 b = bloom_level(colortex6, screen_px, 2.0) * BLOOM_W0 + bloom_level(colortex7, screen_px, 8.0) * BLOOM_W1;
  b += bloom_level(colortex8, screen_px, 32.0) * BLOOM_W2;
  return b;
}

// c is exposed linear color. The level weights sum to 1, and only light above the knee feeds the pyramid.
vec3 bloom_apply(vec3 c, vec2 uv) {
  if (BLOOM_I <= 0.0) {
    return c;
  }
#ifdef NETHER_HAZE_BLOOM
  vec3 g = bloom_gather(uv) * (BLOOM_I * BLOOM_TINT);
  return c + g / (1.0 + 0.4 * luma(g));
#else
  return c + bloom_gather(uv) * BLOOM_I;
#endif
}

#endif

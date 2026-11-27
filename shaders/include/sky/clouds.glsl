#ifndef INCLUDE_CLOUDS
#define INCLUDE_CLOUDS 1

#if CLOUD_SHADOW_REACH > 0
#define CS_FADE_A 1200.0
#define CS_FADE_B 2000.0
#else
#define CS_FADE_A 350.0
#define CS_FADE_B 700.0
#endif
#if CLOUD_SHADOW_MAP > 0 || CLOUD_SHADOW_REACH > 1
#define CS_SUN_A 0.04
#define CS_SUN_B 0.18
#else
#define CS_SUN_A 0.1
#define CS_SUN_B 0.35
#endif

#include "/include/sky/fog.glsl"
#include "/include/sky/cloud_wind.glsl"

// Internal diagnosis switch, not a menu option. 0 off. 1 density only (grey). 2 view optical depth (grey, 1 at depth 10).
// 3 history weight of the accumulation (set in deferred_clouds). 5 the march jitter value (grey; with accumulation on it must average to flat grey, a visible static pattern means the
// jitter does not change per frame). 6 weather core measure at the middle of the span. 7 sun transmittance of the light
// march at the first lit sample. 8 sky occlusion tap at the first lit sample. Debug greys replace the sky behind them
// (transmittance 0).
#ifndef CLOUD_DEBUG
#define CLOUD_DEBUG 0
#endif

#if DIMENSION == 0 && CLOUDS_AMOUNT > 0 && !defined(LOD_PATH)
#define CLOUDS_ACTIVE 1
#if CLOUD_SHADOWS > 0 && CLOUD_SHADOW_MAP > 0
#define CS_MAP_ON 1
#endif
uniform float cloudHeight;
#if CLOUD_EVOLUTION > 0 || DEBUG_VIEW == 39
uniform float cloudBuild;
#endif
// 3D noise (shaders/textures/cloud_shape.bin 64 cubed, cloud_detail.bin 32 cubed; declared in shaders.properties). Only the volume reads them.
uniform sampler3D cloud_shape3d;
uniform sampler3D cloud_detail3d;
#if CLOUD_QUALITY > 0
#define CLOUD_BUFFERED 1
#if CLOUD_QUALITY >= 3
#define CLOUD_BUF_DIV 2.5
#elif CLOUD_QUALITY == 2
#define CLOUD_BUF_DIV 3.0
#else
#define CLOUD_BUF_DIV 4.0
#endif
#endif
#endif


#ifdef CLOUDS_ACTIVE

// ---------------------------------------------------------------------------------------------------------------------
// Tuning constants. Every look value of the cloud volume lives here, so one edit changes it. Lengths are in blocks.
// ---------------------------------------------------------------------------------------------------------------------

// Coverage. Wavelengths of the four noise octaves of the weather map, their weights, and the sum threshold per CLOUDS_AMOUNT
// 1, 2 and 3 (Few, Normal, Many; the sum has a mean of 0.5 and a spread of about 0.1, so these give about 20, 38 and 58
// percent cover). The region noise shifts the threshold by up to half of CLOUD_COV_REGION. Soft is the width of the cover
// edge and core the sum distance above the threshold where the core measure reaches 1. Scatter is the strength of the finer
// noise that breaks the cover into puffs in the broken regions. Weather warp is the domain warp of the map. Type region is
// the share of the type noise (3000 blocks) in the cloud type: more gives whole regions of flat broken cloud or of piled
// cumulus. Deck patch is the strength of the thick and thin patches in rain and overcast (0 is a uniform deck).
const vec4 CLOUD_COV_L = vec4(650.0, 270.0, 120.0, 60.0);
const vec4 CLOUD_COV_W = vec4(0.22, 0.26, 0.28, 0.24);
const vec3 CLOUD_COV_THR = vec3(0.54, 0.47, 0.41);
const float CLOUD_COV_REGION = 0.06;
const float CLOUD_COV_SOFT = 0.05;
const float CLOUD_COV_CORE = 0.12;
const float CLOUD_SCATTER = 0.22;
const float CLOUD_WEATHER_WARP = 40.0;
const float CLOUD_TYPE_REGION = 0.55;
// Evolution (CLOUD_EVOLUTION 1 Slow, 2 Lively). The period divides 3600 s, so the phase has no jump at the wrap of frameTimeCounter.
// D is how far each coverage octave (650, 270, 120, 60 blocks) slides on a circle, in blocks, so big shapes stay in place while
// small puffs form and dissolve. Each octave runs a quarter turn behind the one before (step 1.57), and each patch of about
// CLOUD_EVO_S blocks has its own start phase (gain K turns), so neighbouring patches grow while others thin and the cover in
// view stays near the static cover. The octaves that are not computed at a lod (60 blocks below lod 2) cost nothing.
#if CLOUD_EVOLUTION > 0
const vec4 CLOUD_EVO_D = vec4(0.0, 8.0, 24.0, 16.0);
const float CLOUD_EVO_K = 1.0;
const float CLOUD_EVO_S = 600.0;
#endif
#if CLOUD_EVOLUTION == 1
const float CLOUD_EVO_P = 1200.0;
#elif CLOUD_EVOLUTION == 2
const float CLOUD_EVO_P = 600.0;
#endif
const float CLOUD_DECK_PATCH = 1.2;

// Shape and detail. Period is the world size of one full 3D texture (x, height, z). The shape texture holds Perlin-Worley in
// R and Worley in GBA (4, 8 and 16 cells); the detail texture holds Worley in RGB (3, 6 and 12 cells, so 80, 40 and 20
// blocks) and billow Perlin in A. Warp bends the detail noise, scaled by warp k. Egg is the strength of the height ramp that
// thins a cloud toward its top. Erode is the strength of the squared Worley erosion (lobe term 300 to 600 blocks, detail
// term 80 to 40 blocks) and bump the strength of the cauliflower bumps. Base shift moves the base of a cloud up or down by
// its type, base thin is the density share at the very bottom (the base fades in instead of ending in a hard surface).
// Zenith gap breaks the layer straight overhead (the layer is only 120 to 480 blocks above the eye, so the base is seen
// close up there). Deck streak is the strength of wind-stretched streaks in rain and overcast.
const vec3 CLOUD_SHAPE_PERIOD = vec3(2400.0, 1200.0, 2400.0);
const vec3 CLOUD_DETAIL_PERIOD = vec3(240.0, 120.0, 240.0);
const float CLOUD_WARP = 42.0;
const float CLOUD_WARP_K = 0.15;
const float CLOUD_P_EGG = 0.95;
const float CLOUD_P_ERODE = 1.8;
const float CLOUD_P_BUMP = 1.1;
const float CLOUD_BASE_SHIFT = 70.0;
const float CLOUD_BASE_THIN = 0.3;
const float CLOUD_ZENITH_GAP = 0.35;
const float CLOUD_DECK_STREAK = 0.8;

// Density and edges. Sigma is the extinction per block at full density. The pixel angle is the width of one half
// resolution pixel (the detail octaves fade out by it). Crisp and soft are the width of the final contrast ramp at the top
// and at the base of a cloud.
const float CLOUD_SIGMA = 0.045;
#if CLOUD_QUALITY >= 3
const float CLOUD_PIXEL_ANGLE = 0.0045;
#elif CLOUD_QUALITY == 2
const float CLOUD_PIXEL_ANGLE = 0.0068;
#else
const float CLOUD_PIXEL_ANGLE = 0.009;
#endif
const float CLOUD_P_CRISP = 0.18;
const float CLOUD_P_SOFT = 0.4;

// Light. Gain scales the direct sun term. Ambient is the sky light inside the cloud. Rim is the silver lining strength.
// Thick grey darkens and greys dense cores, so thin parts stay white. Ms a and ms b are the scattering and extinction factor
// of one multiple scattering octave. Cool tints the shade. Tap min is the first light tap distance (taps grow geometrically).
const float CLOUD_LIGHT_GAIN = 1.0;
const float CLOUD_AMBIENT = 0.6;
const float CLOUD_RIM = 0.7;
const float CLOUD_THICK_GREY = 0.3;
const float CLOUD_P_MS_A = 0.45;
const float CLOUD_P_MS_B = 0.5;
const vec3 CLOUD_P_COOL = vec3(0.92, 0.97, 1.04);
const float CLOUD_P_TAP_MIN = 14.0;

// Night. Thin scales the extinction at night (1 is the day value), so thin cloud lets the moon, its halo and the stars through.
// Moon gain scales the moonlight on clouds, moon ambient adds a share of it as fill (so night clouds are not one dark grey),
// cap is the night luma limit as a multiple of the sky luma.
const float CLOUD_NIGHT_THIN = 0.55;
const float CLOUD_MOON_GAIN = 8.5;
const float CLOUD_MOON_AMBIENT = 0.6;
const float CLOUD_NIGHT_CAP = 5.0;
const float CLOUD_NIGHT_CAP_LIT = 9.0;

// Night look. Tint pulls the cloud colour toward the hue of the night sky zenith, floor is the
// lowest body luma as a multiple of the night sky luma, cut is the share of the moon fill removed in deep night,
// edge is the largest lit edge luma as a multiple of the body luma, cap lit is the knee of the night luma limit, twilight is
// the share of the orange twilight light removed from the haze and the luma reference.
const float CN_TINT = 0.5;
const float CN_FLOOR = 0.6;
const float CN_CUT = 0.9;
const float CN_EDGE = 3.0;
const float CN_CAP_LIT = 6.0;
const float CN_TWILIGHT = 0.85;

// Night core (CLOUD_NIGHT_CORE 1 normal, 2 dense). Opaque is the extinction gain in the densest part, rim is the extra lit
// edge light on thin parts, body is the share of the light a dense part keeps (the moon term is 20 to 40 times the sky
// luma, so the body must lose most of it to fall below the night luma knee), body from and body to are the local density
// (d over sigma) where the loss starts and is complete, knee is the per sample luma limit as a multiple of the final limit
// (without it a thin lit shell in front of a dark core sets the pixel colour).
#if CLOUD_NIGHT_CORE == 2
const float CN_CORE_OPAQUE = 5.5;
const float CN_CORE_RIM = 0.5;
const float CN_CORE_BODY = 0.004;
const float CN_CORE_BODY_FROM = 0.08;
const float CN_CORE_BODY_TO = 0.35;
#elif CLOUD_NIGHT_CORE == 1
const float CN_CORE_OPAQUE = 4.0;
const float CN_CORE_RIM = 0.3;
const float CN_CORE_BODY = 0.009;
const float CN_CORE_BODY_FROM = 0.12;
const float CN_CORE_BODY_TO = 0.45;
#endif
#if CLOUD_NIGHT_CORE > 0
const float CN_CORE_KNEE = 1.6;
#endif

// March. Fine min and max are the step length range of the fine pass (longer far away, the growth ends at step far). Fine
// steps and coarse steps bound the two passes, light taps and up taps are the taps toward the sun and the sky per lit sample,
// light every is the number of lit samples that share one measurement, and MS octaves is the number of multiple scattering
// octaves. Stop is the transmittance where the march ends. Range end is the largest distance of the layer, the cloud fades
// out from fade start to range end. Earth R is the radius of the sphere that bends the layer down toward the horizon.
const float CLOUD_EARTH_R = 24000.0;
#if CLOUD_QUALITY >= 3
const float CLOUD_FINE_MIN = 7.0;
const float CLOUD_FINE_MAX = 40.0;
const float CLOUD_STEP_FAR = 3000.0;
const float CLOUD_RANGE_END = 4200.0;
const float CLOUD_FADE_START = 3000.0;
const float CLOUD_STOP = 0.02;
const int CLOUD_LIGHT_TAPS = 8;
const int CLOUD_FINE_STEPS = 160;
const int CLOUD_COARSE_STEPS = 24;
const int CLOUD_UP_TAPS = 3;
const int CLOUD_MS_OCTAVES = 6;
const int CLOUD_LIGHT_EVERY = 2;
const float CLOUD_CLEAR_SKIP = 2.0;
#elif CLOUD_QUALITY == 2
// High tier (CLOUD_QUALITY 2): one ray per 3 by 3 screen pixels, the cheap detail of the Fast tier, more steps and taps.
const float CLOUD_FINE_MIN = 12.0;
const float CLOUD_FINE_MAX = 44.0;
const float CLOUD_STEP_FAR = 2700.0;
const float CLOUD_RANGE_END = 3400.0;
const float CLOUD_FADE_START = 2500.0;
const float CLOUD_STOP = 0.05;
const int CLOUD_LIGHT_TAPS = 5;
const int CLOUD_FINE_STEPS = 90;
const int CLOUD_COARSE_STEPS = 16;
const int CLOUD_UP_TAPS = 2;
const int CLOUD_MS_OCTAVES = 4;
const int CLOUD_LIGHT_EVERY = 2;
const float CLOUD_COV_LOD_FP = 18.0;
const int CLOUD_SHORT_TAPS = 0;
const float CLOUD_STEP_JITTER = 0.3;
const float CLOUD_CLEAR_SKIP = 3.0;
#else
// Fast tier (CLOUD_QUALITY 1): one ray per 4 by 4 screen pixels (CLOUD_BUF_DIV above and the size of colortex9 in
// shaders.properties). Edit this block to move along the speed and quality balance. Cov lod fp is the footprint in blocks
// from where the view march reads the coarse weather map (no finest octave). Short taps is 1 for the three crevice taps at
// near samples, 0 for none. The two finest bump octaves and the finest detail octave are left out in this tier.
const float CLOUD_FINE_MIN = 24.0;
const float CLOUD_FINE_MAX = 48.0;
const float CLOUD_STEP_FAR = 2400.0;
const float CLOUD_RANGE_END = 2800.0;
const float CLOUD_FADE_START = 2000.0;
const float CLOUD_STOP = 0.09;
const int CLOUD_LIGHT_TAPS = 3;
const int CLOUD_FINE_STEPS = 44;
const int CLOUD_COARSE_STEPS = 10;
const int CLOUD_UP_TAPS = 1;
const int CLOUD_MS_OCTAVES = 3;
const int CLOUD_LIGHT_EVERY = 3;
const float CLOUD_COV_LOD_FP = 18.0;
const int CLOUD_SHORT_TAPS = 0;
// Step jitter is the relative spread of each fine step length (the sample positions along the ray move by a different
// amount at every step, so one sample per step does not alias the lump edges into a fixed pattern; the history averages it).
const float CLOUD_STEP_JITTER = 0.4;
const float CLOUD_CLEAR_SKIP = 1.5;
#endif

// Storm. Each value scales through the storm factor (thunder inside the rain deck). Dark and sun lower the sky light and the
// sun term on the cloud, cool shifts the shade per channel, lower and thick move the base down and thicken the deck (blocks),
// density lifts the extinction in rain cloud and tower raises the type toward towering in the cores. 0 gives the plain rain look.
const float CLOUD_STORM_DARK = 0.2;
const float CLOUD_STORM_SUN = 0.07;
const vec3 CLOUD_STORM_COOL = vec3(-0.1, 0.0, -0.08);
const float CLOUD_STORM_LOWER = 10.0;
const float CLOUD_STORM_THICK = 60.0;
const float CLOUD_STORM_DENSITY = 0.8;
const float CLOUD_STORM_TOWER = 0.25;

// Small cells: the weight is 1 where the core measure of the weather blob is low (small cells and the rims of big masses).
// Contrast scales the Worley erosion around its mean, edge narrows the density ramp, top adds a lumpy top, base flattens
// the foot, rim brightens the lit edge. All scale with CLOUD_CELL_S.
const float CLOUD_CELL_S = 0.6;
const float CLOUD_CELL_CONTRAST = 1.3 * CLOUD_CELL_S;
const float CLOUD_CELL_EDGE = 0.4 * CLOUD_CELL_S;
const float CLOUD_CELL_TOP = 0.5 * CLOUD_CELL_S;
const float CLOUD_CELL_BASE = 0.4 * CLOUD_CELL_S;
const float CLOUD_CELL_RIM = 0.8 * CLOUD_CELL_S;
float cloud_cell_w = 0.0;

// Lightning flash: kLightning (0 to 1) gives a blue white gain on the cloud and sky colour. It is applied where the cloud
// result is read, not in the march, so the cloud history never holds the flash. The option scales the peak.
#if LIGHTNING_FLASH > 0
vec3 lightning_gain(float k) {
  return vec3(0.8, 0.92, 1.0) * (k * float(LIGHTNING_FLASH));
}
#endif

// Thin layers. Alto and cirrus are the heights of the two thin layers above the main cloud base.
const float CLOUD_ALTO_Y = 520.0;
const float CLOUD_CIRRUS_Y = 1100.0;

// Shared cloud base height in world Y, used by the sky march, the water reflection, the light shafts and the ground
// shadows. CLOUDS_HEIGHT 0 follows the game value (192.33 if the uniform is unusable). CLOUDS_LIFT_TALL 1 adds up to
// 64 blocks while the camera is above y 200, blended over 96 blocks so the layer never pops (rises no faster than the camera).
float cloud_base_y() {
#if CLOUDS_HEIGHT > 0
  float base = float(CLOUDS_HEIGHT);
#else
  float base = cloudHeight > 1.0 ? cloudHeight : 192.33;
#endif
#if CLOUDS_LIFT_TALL == 1
  base += 64.0 * smoothstep(200.0, 296.0, cameraPosition.y);
#endif
  return base;
}

float cloud_hash2(vec2 p) {
  p = fract(p * vec2(0.1031, 0.1030));
  p += dot(p, p.yx + 33.33);
  return fract((p.x + p.y) * p.x);
}

float cloud_vnoise2(vec2 p) {
  vec2 i = floor(p);
  vec2 f = p - i;
  vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  float a = cloud_hash2(i);
  float b = cloud_hash2(i + vec2(1.0, 0.0));
  float c = cloud_hash2(i + vec2(0.0, 1.0));
  float d = cloud_hash2(i + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Wind frame turned 15 degrees, and a 37 degree turn for the detail octaves, so nothing lines up with the world axes.
const mat2 CLOUD_R15 = mat2(0.96593, -0.25882, 0.25882, 0.96593);
const mat2 CLOUD_ROT = mat2(0.8, -0.6, 0.6, 0.8);

// Weather state for the clouds. wetness is rainStrength smoothed by Iris (half lives in shaders.properties), so coverage
// builds and clears over tens of seconds. rainStrength only leads slightly at the start of rain.
float cloud_rain() {
  return saturate(max(wetness * 1.25, rainStrength * 0.3));
}

float cloud_rain_k() {
  return saturate(cloud_rain() * 1.7);
}

// Thunder never leads the rain deck: thunderStrength is not smoothed, wetness is.
float cloud_storm() {
  return min(thunderStrength, cloud_rain());
}

// Everything the cloud code reads from the weather: rain and rain_k (rain scaled for the deck), storm (thunder inside
// the rain deck) and day (0 at night, 1 in daylight, from the sun height).
struct CloudState {
  float rain;
  float rain_k;
  float storm;
  float day;
};

CloudState cloud_state() {
  CloudState cs;
  cs.rain = cloud_rain();
  cs.rain_k = cloud_rain_k();
  cs.storm = cloud_storm();
  cs.day = smoothstep(-0.12, 0.2, sun_dir_world().y);
  return cs;
}

// Dim factor of the sky light on the cloud and of the sun through it. Storm darkens both further.
float cloud_amb_dim(CloudState cs) {
  return mix(1.0, 0.55 - CLOUD_STORM_DARK * cs.storm, cs.rain);
}

float cloud_sun_block(CloudState cs) {
  return 1.0 - cs.rain * (0.9 + CLOUD_STORM_SUN * cs.storm);
}

// Smooth absolute value: round lobes with a soft crease instead of a sharp one.
float cloud_sabs(float x) {
  return sqrt(x * x + 0.012);
}

// Slab of the cloud layer: x is the base height, y the full thickness.
vec2 cloud_slab() {
  CloudState cs = cloud_state();
  return vec2(cloud_base_y() - 22.0 * cs.rain - CLOUD_STORM_LOWER * cs.storm, mix(360.0, 200.0, cs.rain) + CLOUD_STORM_THICK * cs.storm);
}

// Weather map at world xz. x is the cloud mask 0 to 1 (0 is clear sky), y is the cloud type: low is thin flat stratus,
// mid is cumulus, high is towering. z is the local rain amount, w is the core measure (0 at the rim of a cloud, 1 well inside).
// Four octaves of smooth noise (CLOUD_COV_L) after a domain warp give organic masses of every size with
// clear lanes between them; the sum is compared with a threshold that depends on CLOUDS_AMOUNT. A regional noise (6000
// blocks) lifts or lowers the threshold and, where it is high, a finer noise breaks the cover into scattered low puffs.
// Rain moves in as a front: the local amount leads in places that sit early along a ragged line across the wind and lags
// elsewhere, so at 0 and 1 the amount is uniform. lod 2 is the full map, 1 the coarse map (no finest octave), 0 the cheap
// map for the light taps and the ground shadow (the two large octaves only). Shared by the volume, the flat tier, the water
// reflection and the shadows.
vec4 cloud_weather_lod_t(vec2 xz, float t, int lod) {
  bool fine = lod > 1;
  vec2 q = CLOUD_R15 * (xz + cloud_wind(t));
  vec2 a = q + CLOUD_WEATHER_WARP * vec2(sin(q.y * (1.0 / 410.0) + 1.3), sin(q.x * (1.0 / 530.0) + 4.1));
  if (fine) {
    a += 0.2 * CLOUD_WEATHER_WARP * vec2(sin(q.y * (1.0 / 157.0)), sin(q.x * (1.0 / 191.0) + 2.0));
  }
  float reg = cloud_vnoise2(a * (1.0 / 6000.0) + vec2(3.0, 5.0));
#if CLOUD_EVOLUTION > 0
  float evp = 6.2831853 * t / CLOUD_EVO_P;
  float eh = 6.2831853 * CLOUD_EVO_K * cloud_vnoise2(a * (1.0 / CLOUD_EVO_S) + vec2(2.3, 7.1));
  vec4 eph = evp + eh + vec4(0.0, 1.57, 3.14, 4.71);
  vec4 emag = (1.0 + 0.6 * cloudBuild) * CLOUD_EVO_D / CLOUD_COV_L;
  vec4 ecos = emag * cos(eph);
  vec4 esin = emag * sin(eph);
  vec2 e1 = vec2(ecos.x, esin.x);
  vec2 e2 = vec2(ecos.y, esin.y);
  vec2 e3 = vec2(ecos.z, esin.z);
  vec2 e4 = vec2(ecos.w, esin.w);
#else
  vec2 e1 = vec2(0.0);
  vec2 e2 = vec2(0.0);
#endif
  float n1 = cloud_vnoise2(a * (1.0 / CLOUD_COV_L.x) + vec2(11.3, 4.7) + e1);
  float n2 = cloud_vnoise2(a * (1.0 / CLOUD_COV_L.y) + vec2(9.1, 2.7) + e2);
  CloudState cs = cloud_state();
  float rk = 0.0;
  if (cs.rain > 0.0) {
    vec2 wp = vec2(-CLOUD_WIND_DIR.y, CLOUD_WIND_DIR.x);
    float fr = cloud_vnoise2(vec2(dot(xz, CLOUD_WIND_DIR) * (1.0 / 3200.0), dot(xz, wp) * (1.0 / 7000.0)) + vec2(4.2, 1.7));
    float g = smoothstep(0.15, 0.85, fr);
    rk = saturate(cs.rain_k * 2.2 - 1.2 * g);
  }
#if CLOUD_EVOLUTION > 0
  float n3 = cloud_vnoise2(a * (1.0 / CLOUD_COV_L.z) + vec2(1.9, 6.3) + e3);
#else
  float n3 = cloud_vnoise2(a * (1.0 / CLOUD_COV_L.z) + vec2(1.9, 6.3));
#endif
  float n4 = 0.5;
  float s2 = 0.5;
  if (lod > 0) {
    s2 = cloud_vnoise2(CLOUD_ROT * a * (1.0 / 160.0) + vec2(2.2, 8.8));
  }
  if (fine) {
#if CLOUD_EVOLUTION > 0
    n4 = cloud_vnoise2(CLOUD_ROT * a * (1.0 / CLOUD_COV_L.w) + vec2(7.4, 3.6) + e4);
#else
    n4 = cloud_vnoise2(CLOUD_ROT * a * (1.0 / CLOUD_COV_L.w) + vec2(7.4, 3.6));
#endif
  }
  float s = dot(vec4(n1, n2, n3, n4), CLOUD_COV_W);
  float scat = smoothstep(0.45, 0.75, reg);
  s += CLOUD_SCATTER * scat * (s2 - 0.5);
  float thr0 = CLOUDS_AMOUNT == 1 ? CLOUD_COV_THR.x : (CLOUDS_AMOUNT == 2 ? CLOUD_COV_THR.y : CLOUD_COV_THR.z);
  thr0 -= (reg - 0.5) * CLOUD_COV_REGION;
#if CLOUD_EVOLUTION > 0
  thr0 -= 0.04 * cloudBuild;
#endif
  // Rain and overcast: the deck is lifted by large patches, so thick and thin parts alternate.
  float deck = 0.2 * rk * mix(1.0 - CLOUD_DECK_PATCH * 0.65, 1.0 + CLOUD_DECK_PATCH * 0.3, saturate(n2 * 0.7 + reg * 0.5 + 0.1));
  float thr = thr0 - 0.12 * rk;
  float c = smoothstep(thr, thr + CLOUD_COV_SOFT, s + deck);
  c = saturate(c + rk * 0.6);
  float k = saturate((s + deck - thr) * (1.0 / CLOUD_COV_CORE));
  float tyr = lod > 0 ? cloud_vnoise2(a * (1.0 / 3000.0) + vec2(5.5, 2.2)) : 0.5;
  float tb = saturate(0.5 + (mix(n2, tyr, CLOUD_TYPE_REGION) - 0.5) * 1.5 + 0.35 * (k - 0.5) + CLOUD_STORM_TOWER * cs.storm * (k - 0.3));
  float ty = mix(tb, 0.3, scat * (1.0 - k));
  return vec4(c, ty, rk, k);
}

// frameTimeCounter wraps at 3600 s, which would move the whole field by one hour of wind at once. For CLOUD_WRAP_FADE seconds
// after the wrap the field is blended from the old time base (t + 3600) to the new one. The evolution periods divide 3600 s,
// so their phase does not jump. The blend uses a loop so the field function is compiled once.
const float CLOUD_WRAP_FADE = 6.0;
vec4 cloud_weather_lod(vec2 xz, float t, int lod) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, t);
  if (k >= 1.0) {
    return cloud_weather_lod_t(xz, t, lod);
  }
  vec4 acc = vec4(0.0);
  for (int i = 0; i < 2; i++) {
    acc += (i == 0 ? 1.0 - k : k) * cloud_weather_lod_t(xz, i == 0 ? t + 3600.0 : t, lod);
  }
  return acc;
}

vec4 cloud_weather4(vec2 xz, float t, bool fine) {
  return cloud_weather_lod(xz, t, fine ? 2 : 1);
}

vec3 cloud_weather(vec2 xz, float t, bool fine) {
  return cloud_weather4(xz, t, fine).xyz;
}

// Altitude of a world position over the curved layer reference: the layer sits on a sphere of radius CLOUD_EARTH_R under
// the camera, so far clouds come down toward the horizon.
float cloud_alt(vec3 p) {
  vec3 r = p - cameraPosition;
  r.y += cameraPosition.y + CLOUD_EARTH_R;
  return length(r) - CLOUD_EARTH_R;
}

// Cloud extinction per block at world position p. hf returns the height inside the cloud, 0 at the base and 1 at its
// top. skip returns how much longer than normal the march may step from here (CLOUD_CLEAR_SKIP in clear sky, 1.4 in air above a dome,
// 1 inside or next to cloud). lod 1 is the view march, lod 0 the light taps. The shape is a footprint rule: the core
// measure k of the weather blob minus a ramp that grows with the height fraction u, so the base is wide and
// flat, the top is round and the middle of a big blob is the tallest. Noises on the height vary the tops further. Worley
// erosion and bumps cut lobes into it (after a two scale domain warp) and a ramp ends it: sharp at the sides, soft at the
// top and far away.
float cloud_density_t(vec3 p, float t, float fp, int lod, out float hf, out float skip) {
  hf = 0.0;
  skip = 1.0;
  vec2 sl = cloud_slab();
  float alt = cloud_alt(p);
  float h0 = (alt - sl.x) / sl.y;
  if (h0 < -0.25 || h0 > 1.0) {
    return 0.0;
  }
  float hs = max(h0, 0.0) * sl.y;
#if CLOUD_QUALITY >= 3
  vec4 cw = cloud_weather_lod(p.xz + CLOUD_WIND_DIR * (0.04 * hs), t, lod > 0 ? 2 : 0);
#else
  vec4 cw = cloud_weather_lod(p.xz + CLOUD_WIND_DIR * (0.04 * hs), t, lod > 0 ? (fp > CLOUD_COV_LOD_FP ? 1 : 2) : 0);
#endif
  if (cw.x <= 0.002) {
    skip = CLOUD_CLEAR_SKIP;
    return 0.0;
  }
  float rk = cw.z;
  float cellw = (1.0 - smoothstep(0.05, 0.55, cw.w)) * (1.0 - rk);
  cloud_cell_w = cellw;
  float h = h0 - (cw.y - 0.5) * (CLOUD_BASE_SHIFT / sl.y) * (1.0 - rk);
  if (h < 0.0 || h > 1.0) {
    return 0.0;
  }
  float tall = smoothstep(0.65, 0.95, cw.y);
  float flat_k = 1.0 - smoothstep(0.15, 0.45, cw.y);
  float thin = 1.0 - smoothstep(0.04, 0.16, cw.y);
  float ht = mix(mix(0.28, 0.46, tall), 0.15, flat_k);
  ht = mix(ht, 0.1, thin);
  ht = mix(ht, 0.5, rk);
  float bn = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 230.0) + vec2(3.3, 8.8));
  ht *= mix(0.78, 1.22, bn);
  ht *= mix(0.65, 1.45, cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 1500.0) + vec2(9.7, 4.1)));
  float b2 = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 85.0) + vec2(8.1, 2.4));
  ht *= 1.0 + CLOUD_CELL_TOP * cellw * (b2 - 0.5) * 1.6;
  float hb = h + (bn - 0.5) * 0.16 * (1.0 - 0.5 * flat_k) + (b2 - 0.5) * 0.08;
  float bot = smoothstep(0.0, mix(0.05, 0.11, flat_k) * (1.0 - CLOUD_CELL_BASE * cellw), hb);
  float u = h / ht;
  float kk = saturate(cw.w * 1.15 + 0.05);
  vec2 wnd = cloud_wind(t);
  vec3 pw = vec3(p.x + wnd.x, alt + t * 0.4, p.z + wnd.y);
  pw.xz += CLOUD_WARP_K * CLOUD_WARP * vec2(sin(pw.y * 0.05 + pw.z * 0.021), cos(pw.y * 0.043 + pw.x * 0.019));
  pw.xz += CLOUD_WARP_K * 0.3 * CLOUD_WARP * vec2(sin(pw.z * 0.071 + pw.y * 0.11), cos(pw.x * 0.083 - pw.y * 0.09));
  // Egg: the core measure minus a height ramp, so the base is wide and the top thin. Two Worley erosion terms, squared and
  // weighted by how far the egg is from solid, cut lobes into it (thick cores resist). A contrast ramp that is wide at the
  // base and narrow at the top ends it: soft bases, crisp tops. The lobe term is mixed between 600 and 300 blocks by a
  // 1100 block noise, so lobes have mixed sizes. Light taps (lod 0) skip the detail tap.
  float egg = saturate(kk * 1.4 + 0.1 - CLOUD_P_EGG * pow(0.75 * u, 2.2)) * bot;
  float d0 = egg * mix(CLOUD_BASE_THIN, 1.0, smoothstep(0.0, 0.3, u + (b2 - 0.5) * 0.5));
  float zen = 1.0 - smoothstep(120.0, 800.0, length(p.xz - cameraPosition.xz));
  d0 *= mix(1.0, smoothstep(0.25, 0.55, bn), CLOUD_ZENITH_GAP * zen * (1.0 - rk));
  if (rk > 0.02) {
    vec2 dq = CLOUD_R15 * (p.xz + cloud_wind(t));
    float st = cloud_vnoise2(vec2(dq.x * (1.0 / 180.0), dq.y * (1.0 / 620.0)) + vec2(2.6, 9.4));
    d0 *= mix(1.0, 0.4 + 1.1 * st, rk * CLOUD_DECK_STREAK);
  }
  d0 *= smoothstep(0.02, 0.5, cw.x) * (1.0 - 0.6 * thin * (1.0 - rk));
  if (rk > 0.02) {
    float rp = cloud_vnoise2(CLOUD_ROT * (p.xz + cloud_wind(t)) * (1.0 / 260.0) + vec2(5.2, 1.9));
    d0 *= mix(1.0, 0.45 + 1.2 * rp, rk * 0.9);
  }
  hf = saturate(h / max(ht, 0.06));
  if (d0 <= 0.0) {
    skip = 1.4;
    return 0.0;
  }
  // The shape texture is read at 3.5 times its scale (its y period is half the xz period, so the height factor is 1.75):
  // round cells of about 170 and 85 blocks, mixed by a 700 block noise. The detail term is two billow octaves (80 and 40
  // blocks) that fade by footprint. At CLOUD_QUALITY 1 the march steps are 24 to 34 blocks, about one sample per
  // feature, so the 40 block octave can still alias there.
  vec4 sh = textureLod(cloud_shape3d, vec3(pw.x, 0.42 * pw.y, pw.z) * (6.0 / CLOUD_SHAPE_PERIOD), 0.0);
  float lw = smoothstep(0.35, 0.65, cloud_vnoise2(CLOUD_ROT * (p.xz + wnd) * (1.0 / 700.0) + vec2(6.1, 1.7)));
  float e1 = mix(0.45, smoothstep(0.25, 0.72, 1.0 - mix(sh.g, sh.b, lw)), 1.0 - smoothstep(40.0, 110.0, fp));
  float e2 = 0.5;
  float bump = 0.0;
  if (lod > 0) {
    vec2 rr = CLOUD_ROT * pw.xz;
    // Cauliflower: three finer billow octaves (27, 13 and 7 blocks) are added as bumps, strongest where the density is low
    // (edges and tops). Each fades to its mean with the pixel footprint, so it never aliases.
    vec3 q3 = vec3(rr.x, 0.5 * pw.y, rr.y) * (3.1 / CLOUD_DETAIL_PERIOD);
    vec4 db = textureLod(cloud_detail3d, q3, 0.0);
    float g1 = 1.0 - smoothstep(12.0, 40.0, fp);
#if CLOUD_QUALITY >= 3
    float g2 = 1.0 - smoothstep(6.0, 20.0, fp);
    float g3 = 1.0 - smoothstep(3.0, 10.0, fp);
    float bub = 0.5 * mix(0.5, db.r, g1) + 0.3 * mix(0.5, db.g, g2) + 0.2 * mix(0.5, db.b, g3);
#else
    float bub = 0.7 * mix(0.5, db.r, g1) + 0.15;
#endif
    bump = smoothstep(0.3, 0.75, bub) - 0.5;
    vec4 dt = textureLod(cloud_detail3d, vec3(rr.x, 0.5 * pw.y, rr.y) / CLOUD_DETAIL_PERIOD, 0.0);
    float f1 = 1.0 - smoothstep(16.0, 48.0, fp);
    float f2 = 1.0 - smoothstep(8.0, 24.0, fp);
#if CLOUD_QUALITY >= 3
    float f3 = 1.0 - smoothstep(4.0, 12.0, fp);
    e2 = 0.4 * mix(0.5, 1.0 - dt.r, f1) + 0.33 * mix(0.5, 1.0 - dt.g, f2) + 0.27 * mix(0.5, 1.0 - dt.b, f3);
#else
    e2 = 0.55 * mix(0.5, 1.0 - dt.r, f1) + 0.45 * mix(0.5, 1.0 - dt.g, f2);
#endif
    e2 = smoothstep(0.3, 0.7, e2);
  }
  float we = 0.6 * (1.0 - 0.3 * hf);
  float eterm = (1.0 - we) * e1 * e1 + we * e2 * e2;
  if (lod > 0) {
    eterm = max(0.23 + (eterm - 0.23) * (1.0 + CLOUD_CELL_CONTRAST * cellw), 0.0);
  }
  float eros = CLOUD_P_ERODE * eterm * (1.0 + 0.5 * (1.0 - d0));
  float d1 = d0 - eros * (1.0 + 0.6 * rk) + 0.03 + 0.2 * rk + CLOUD_P_BUMP * bump * smoothstep(0.02, 0.25, d0) * (1.0 - 0.8 * smoothstep(0.3, 0.95, d0));
  float sw = mix(CLOUD_P_SOFT, CLOUD_P_CRISP, smoothstep(0.1, 0.7, hf)) + 0.25 * saturate((fp - 2.0) * (1.0 / 11.0));
  sw *= 1.0 - CLOUD_CELL_EDGE * cellw;
  return smoothstep(0.08, 0.08 + min(sw, 0.9), d1) * (1.0 + (1.0 - 0.6 * rk) * (1.0 - smoothstep(0.0, 0.3, hf))) * (1.0 - 0.4 * e2) * (1.0 - 0.3 * e1) * CLOUD_SIGMA * (1.0 + (0.6 + CLOUD_STORM_DENSITY * cloud_storm()) * rk);
}

float cloud_density(vec3 p, float t, float fp, int lod, out float hf, out float skip) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, t);
  if (k >= 1.0) {
    return cloud_density_t(p, t, fp, lod, hf, skip);
  }
  float d = 0.0;
  hf = 0.0;
  skip = 1.0;
  for (int i = 0; i < 2; i++) {
    float wi = i == 0 ? 1.0 - k : k;
    float h2;
    float s2;
    d += wi * cloud_density_t(p, i == 0 ? t + 3600.0 : t, fp, lod, h2, s2);
    hf += wi * h2;
    skip = min(skip, s2);
  }
  return d;
}

// Thickness 0 to 1 of the flat cloud plane at world xz: the weather map with a 2D billow erosion. Used by tier 0 and by
// the water reflection.
float cloud_plane_thick_t(vec2 xz, float t) {
  vec3 cw = cloud_weather(xz, t, true);
  if (cw.x <= 0.002) {
    return 0.0;
  }
  vec2 q = CLOUD_ROT * (CLOUD_R15 * (xz + cloud_wind(t)));
  float n = 0.5 * cloud_sabs(2.0 * cloud_vnoise2(q * (1.0 / 90.0) + vec2(6.6, 1.1)) - 1.0) +
            0.3 * cloud_vnoise2(vec2(q.y, -q.x) * (1.0 / 40.0) + vec2(1.7, 0.3)) +
            0.2 * cloud_vnoise2(q * (1.0 / 18.0) + vec2(4.1, 2.3));
  float d = saturate(cw.x * 1.5 - 0.1 + (n - 0.4) * 0.9 * (1.0 - cloud_state().rain * 0.6));
  return d * d * (3.0 - 2.0 * d);
}

float cloud_plane_thick(vec2 xz, float t) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, t);
  if (k >= 1.0) {
    return cloud_plane_thick_t(xz, t);
  }
  float d = 0.0;
  for (int i = 0; i < 2; i++) {
    d += (i == 0 ? 1.0 - k : k) * cloud_plane_thick_t(xz, i == 0 ? t + 3600.0 : t);
  }
  return d;
}

// Opacity of the plane approximation for the water reflection.
float cloud_reflect_alpha(vec2 xz) {
  return 1.0 - exp(-6.0 * cloud_plane_thick(xz, frameTimeCounter));
}

#if CLOUD_SHADOWS > 0
#ifdef CS_MAP_ON
// Cloud shadow map. A square of CSM_SIZE texels over CSM_WIDTH blocks in the cloud plane (world xz), centred on the camera
// and snapped to the texel grid, so a texel always stays at the same world position and the shadows cannot swim. It is
// written once per frame by the prepare pass (program/prepare_cloudmap.glsl) into colortex13. g is the visible coverage the
// sky multiplies into the density. Wind and time are the sky's, so the shadows move with the clouds.
const float CSM_SIZE = 256.0;
const float CSM_WIDTH = 3072.0;
const float CSM_TEXEL = CSM_WIDTH / CSM_SIZE;
const float CSM_PLANE = 0.3;

vec2 cloud_shadow_map_origin() {
  return floor(cameraPosition.xz / CSM_TEXEL) * CSM_TEXEL;
}

#ifdef CS_MAP_WRITE
vec4 cloud_shadow_map_texel(ivec2 px) {
  vec2 xz = cloud_shadow_map_origin() + (vec2(px) + 0.5 - 0.5 * CSM_SIZE) * CSM_TEXEL;
  vec2 sl = cloud_slab();
  vec2 wxz = xz + CLOUD_WIND_DIR * (0.04 * CSM_PLANE * sl.y);
  float cov = smoothstep(0.02, 0.5, cloud_weather_lod(wxz, frameTimeCounter, 1).x);
  return vec4(0.0, cov, 0.0, 0.0);
}
#else
uniform sampler2D colortex13;

// Map value under a camera relative position rel, 0 (no cloud) to 1 (full shadow before the strength). It carries the
// edge fade of the map and the gate for points above the cloud plane, but no sun or rain gate. The point is carried
// along the sun to the cloud plane, with the curved layer taken into account in two steps.
float cloud_shadow_opacity(vec3 rel) {
  vec3 l = sun_dir_world();
  vec3 p = cameraPosition + rel;
  vec2 sl = cloud_slab();
  float plane = sl.x + CSM_PLANE * sl.y;
  float below = 1.0 - smoothstep(plane, sl.x + sl.y, p.y);
  if (below <= 0.0) {
    return 0.0;
  }
  float mu = max(l.y, 0.05);
  vec2 xz = p.xz;
  vec2 d = p.xz - cameraPosition.xz;
  for (int i = 0; i < 2; i++) {
    xz = p.xz + l.xz * ((plane - dot(d, d) * (0.5 / CLOUD_EARTH_R) - p.y) / mu);
    d = xz - cameraPosition.xz;
  }
  vec2 f = (xz - cloud_shadow_map_origin()) * (1.0 / CSM_TEXEL) + 0.5 * CSM_SIZE - 0.5;
  vec2 e = abs(f + 0.5 - 0.5 * CSM_SIZE) * (1.0 / CSM_SIZE);
  float edge = 1.0 - smoothstep(0.38, 0.5, max(e.x, e.y));
  if (edge <= 0.0) {
    return 0.0;
  }
  ivec2 i0 = ivec2(floor(f));
  vec2 w = f - vec2(i0);
  ivec2 hi = ivec2(int(CSM_SIZE) - 1);
  vec2 a = texelFetch(colortex13, clamp(i0, ivec2(0), hi), 0).rg;
  vec2 b = texelFetch(colortex13, clamp(i0 + ivec2(1, 0), ivec2(0), hi), 0).rg;
  vec2 c = texelFetch(colortex13, clamp(i0 + ivec2(0, 1), ivec2(0), hi), 0).rg;
  vec2 g = texelFetch(colortex13, clamp(i0 + ivec2(1, 1), ivec2(0), hi), 0).rg;
  vec2 m = mix(mix(a, b, w.x), mix(c, g, w.x), w.y);
  return m.y * below * edge;
}

#if DEBUG_VIEW == 36
// The whole map over the screen with the lookup's texel convention (u to the first index, v to the second). Red is
// 1 - exp(-tau), green is the coverage, blue is 1 where the texel is exactly zero in both channels.
vec3 cloud_shadow_debug_map(vec2 uv) {
  vec2 m = texelFetch(colortex13, clamp(ivec2(uv * CSM_SIZE), ivec2(0), ivec2(int(CSM_SIZE) - 1)), 0).rg;
  return vec3(1.0 - exp(-m.x), m.y, (m.x == 0.0 && m.y == 0.0) ? 1.0 : 0.0);
}
#endif

#if DEBUG_VIEW == 38
// The lookup of cloud_shadow_opacity without the sun and rain gates, plus the raw texel nearest to the lookup point.
// Red is 1 - opacity (what the lighting multiplies in). Green is 1 - coverage of the nearest texel. Blue is 1 when that
// texel is empty (both channels zero) and 0 otherwise. Red and green should agree under a working lookup; red 1 with
// blue 1 means the map is empty at the lookup point; red 1 with blue 0 means the lookup math removes a filled texel.
vec3 cloud_shadow_debug_lookup(vec3 rel) {
  vec3 l = sun_dir_world();
  vec3 p = cameraPosition + rel;
  vec2 sl = cloud_slab();
  float plane = sl.x + CSM_PLANE * sl.y;
  vec2 xz = p.xz;
  vec2 d = p.xz - cameraPosition.xz;
  for (int i = 0; i < 2; i++) {
    xz = p.xz + l.xz * ((plane - dot(d, d) * (0.5 / CLOUD_EARTH_R) - p.y) / max(l.y, 0.05));
    d = xz - cameraPosition.xz;
  }
  vec2 f = (xz - cloud_shadow_map_origin()) * (1.0 / CSM_TEXEL) + 0.5 * CSM_SIZE - 0.5;
  vec2 m = texelFetch(colortex13, clamp(ivec2(floor(f + 0.5)), ivec2(0), ivec2(int(CSM_SIZE) - 1)), 0).rg;
  return vec3(1.0 - cloud_shadow_opacity(rel), 1.0 - m.y, (m.x == 0.0 && m.y == 0.0) ? 1.0 : 0.0);
}
#endif
#endif

#ifndef CS_MAP_WRITE
// Share of the sun that passes the cloud layer above the point at camera relative position rel (1 means no shadow).
// max_s is the strongest shadow. No shadow at a low sun or in rain.
float cloud_shadow_at(vec3 rel, float max_s) {
  float k = smoothstep(CS_SUN_A, CS_SUN_B, sun_dir_world().y) * (1.0 - cloud_state().rain);
  if (k <= 0.0) {
    return 1.0;
  }
  return 1.0 - max_s * k * cloud_shadow_opacity(rel);
}

float cloud_ground_shadow(vec3 rel) {
  return cloud_shadow_at(rel, CLOUD_SHADOW_STRENGTH);
}
#endif
#else
// Share of the sun that passes the cloud layer above the point at camera relative position rel (1 means no shadow).
// The point is carried along the sun direction to the mid plane of the layer and looks up the same weather map as the
// march (low frequency only: CLOUD_SHADOWS 1 drops the 190 block octave), so shadows sit under the clouds. The edge
// widens with the distance to the plane and the distance to the camera. max_s is the strongest shadow. No shadow above
// the layer, at a low sun or in rain. It fades out between CS_FADE_A and CS_FADE_B blocks (350 to 700, or 1200 to 2000
// with CLOUD_SHADOW_REACH). Beyond 300 blocks the reach options read the cheap weather map.
float cloud_shadow_at(vec3 rel, float max_s) {
  vec3 l = sun_dir_world();
  float dist = length(rel.xz);
  float k = smoothstep(CS_SUN_A, CS_SUN_B, l.y) * (1.0 - cloud_state().rain) * (1.0 - smoothstep(CS_FADE_A, CS_FADE_B, dist));
  if (k <= 0.0) {
    return 1.0;
  }
  vec3 p = cameraPosition + rel;
  vec2 sl = cloud_slab();
  float mid = sl.x + 0.35 * sl.y;
  float below = 1.0 - smoothstep(mid, sl.x + sl.y, p.y);
  if (below <= 0.0) {
    return 1.0;
  }
  float dy = mid - p.y;
  vec2 xz = p.xz + l.xz * (dy / max(l.y, 0.1));
#if CLOUD_SHADOW_REACH > 0
  int wlod = dist > 300.0 ? 0 : (CLOUD_SHADOWS > 1 ? 2 : 1);
  float c = cloud_weather_lod(xz, frameTimeCounter, wlod).x;
#else
  float c = cloud_weather(xz, frameTimeCounter, CLOUD_SHADOWS > 1).x;
#endif
  float soft = 0.2 + 0.25 * saturate(abs(dy) / sl.y) + 0.15 * saturate(dist / 2000.0);
  return 1.0 - max_s * smoothstep(0.03, 0.03 + soft, c) * below * k;
}

// Ground shadow on the direct sun term. At most 0.6, so clear sun always keeps 40 percent.
float cloud_ground_shadow(vec3 rel) {
  return cloud_shadow_at(rel, 0.6);
}
#endif
#endif

float cloud_ign() {
#ifdef STAGE_FRAGMENT
#ifdef CLOUD_JITTER_FRAME
  float bn = texelFetch(noisetex, ivec2(gl_FragCoord.xy) & ivec2(255), 0).r;
  return fract(bn + 0.61803399 * float(CLOUD_JITTER_FRAME % 1024));
#else
  return fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
#endif
#else
  return 0.5;
#endif
}

// Weight of the golden hour look: 1 for a sun on the horizon, 0 from a sun height of 25 degrees up, and 0 at night.
// Rain removes it, so a dusk deck stays grey.
// dw is the day weight from cloud_light: 1 by day, 0 at night, fading over the twilight with CLOUD_TWILIGHT_BLEND.
float cloud_golden(float sun_y, float dw, float rain) {
  return (1.0 - smoothstep(0.15, 0.42, sun_y)) * (1.0 - rain) * dw;
}

vec3 cloud_moon_color() {
  return vec3(0.55, 0.68, 1.0) * 0.05 * CLOUD_MOON_GAIN * moon_phase_scale() * NIGHT_BRIGHTNESS;
}

// Color of the sun after its path through a clean atmosphere: the blue loses most at a long path, so the light turns
// yellow, orange and red as the sun sinks. Largest channel is 1. CLOUD_SUN_TINT is the exponent, 0 gives white.
// The golden weight raises the exponent so the low sun keeps its saturation.
vec3 cloud_sun_tint(float mu, float golden) {
  float m0 = max(mu, 0.02);
  float m = 1.0 / (m0 + 0.50572 * pow(degrees(asin(min(m0, 1.0))) + 6.07995, -1.6364));
  vec3 t = exp(-vec3(0.10, 0.17, 0.32) * m);
  return pow(t / t.r, vec3(CLOUD_SUN_TINT * (1.0 + 0.8 * golden)));
}

// Light colors shared by all tiers. Returns the day weight dw (1 by day, 0 at night) and the dominant light direction in ld
// with its color in sun_c. SUNSET_WARMTH adds a golden pull for a low sun on top of the physical tint.
// The twilight blend fades the sun out and the moon in over sun heights -0.10 to 0.14. The light of the weaker body is
// added to the color, the direction is the one of the stronger body. The swap happens where the sun is nearly dark.
float cloud_light(out vec3 ld, out vec3 sun_c) {
  vec3 s = sun_dir_world();
  float dw = smoothstep(-0.10, 0.14, s.y);
  vec3 day_c = vec3(0.0);
  if (dw > 0.0) {
    day_c = cloud_sun_tint(s.y, cloud_golden(s.y, 1.0, cloud_state().rain)) * (2.0 * CLOUD_SUN_STRENGTH * mix(0.55, 1.0, smoothstep(0.0, 0.3, s.y)));
    float warm = SUNSET_WARMTH * smoothstep(-0.10, 0.14, s.y) * (1.0 - smoothstep(0.12, 0.4, s.y));
    day_c *= mix(vec3(1.0), vec3(1.0, 0.74, 0.48), saturate(0.45 * warm));
    day_c *= 1.0 - 0.22 * lowsun_k();
  }
  vec3 eff_day = day_c * dw;
  vec3 eff_moon = cloud_moon_color() * (1.0 - dw);
  ld = luma(eff_day) > luma(eff_moon) ? s : -s;
  sun_c = eff_day + eff_moon;
  return dw;
}

// Night sky luma without the twilight glow and the zenith hue of the night sky. twk is 1 for a sun height below -0.06 and 0
// from 0.02 up, so day is untouched. The glow only adds to the sky luma, so the reference is the smaller of the two.
float cloud_night_ref(vec3 dir, vec3 sky, vec3 sky_up, out vec3 hue, out float twk) {
  twk = (1.0 - smoothstep(-0.06, 0.02, sun_dir_world().y)) * CN_TWILIGHT;
  float lu = max(luma(sky_up), 0.0001);
  hue = sky_up / lu;
  float lnight = lu * mix(1.0, 2.6, exp(-3.4 * clamp(dir.y, 0.0, 1.0)));
  return mix(luma(sky), min(luma(sky), 1.5 * lnight), twk);
}

// Final grading shared by all tiers: haze for distant clouds, the night luma cap, rain desaturation.
vec3 cloud_finish(vec3 rgb, float dist, vec3 dir, vec3 sky, float dw, float lit_cap) {
  vec3 lin;
  vec3 fc = fog_color_at(dir);
  float lref = luma(sky);
  if (dw < 1.0) {
    vec3 nhue;
    float twk;
    lref = cloud_night_ref(dir, sky, sky_radiance(vec3(0.0, 1.0, 0.0)), nhue, twk);
    float lf = luma(fc);
    fc = mix(fc, nhue * min(lf, 1.5 * lref), twk);
  }
  vec3 t = fog_scatter(dist, dir, fc, lin);
  rgb = rgb * t + lin;
  if (dw < 1.0) {
    // Soft knee instead of a hard min: a hard cap makes thick cloud a flat plateau with a step at its edge.
    CloudState cs = cloud_state();
    float nk_lit = lit_cap * (1.0 - smoothstep(0.0, 0.45, cs.day)) * (1.0 - cs.rain);
    float cap = mix(CLOUD_NIGHT_CAP, mix(CLOUD_NIGHT_CAP_LIT, CN_CAP_LIT, saturate(1.0 - smoothstep(0.0, 0.45, cs.day))), nk_lit) * lref + 0.004;
    rgb *= mix(1.0, pow(1.0 + pow(luma(rgb) / cap, 3.0), -1.0 / 3.0), 1.0 - dw);
  }
  CloudState cst = cloud_state();
#if RAIN_SKY_TINT > 0
  float lag = rainStrength * (1.0 - cst.rain);
  float tk = lag * (0.3 + 0.7 * cst.day) * (RAIN_SKY_TINT == 2 ? 0.75 : 0.5);
  rgb = mix(rgb, vec3(luma(rgb)) * vec3(0.88, 0.95, 1.05) * 0.6, tk);
#endif
  return mix(rgb, vec3(luma(rgb) * 0.8), cst.rain * 0.5);
}

#if CLOUD_QUALITY == 0

// Tier 0: one analytic plane. Thickness drives the opacity (1 - exp), two taps toward the light give the self shadow.
vec4 cloud_main(vec3 dir, vec3 sky) {
  float ay = abs(dir.y);
  vec2 sl = cloud_slab();
  float h = sl.x + 0.35 * sl.y - cameraPosition.y;
  if (ay < 0.01 || h * dir.y <= 0.0) {
    return vec4(0.0, 0.0, 0.0, 1.0);
  }
  float t = abs(h) / ay;
  if (t > 4200.0) {
    return vec4(0.0, 0.0, 0.0, 1.0);
  }
  vec2 hit = cameraPosition.xz + dir.xz * t;
  float time = frameTimeCounter;
  float thick = cloud_plane_thick(hit, time);
  float a = 1.0 - exp(-6.0 * thick);
  float fade = smoothstep(0.01, 0.05, ay) * smoothstep(2.0, 30.0, abs(h));
  if (a * fade < 0.003) {
    return vec4(0.0, 0.0, 0.0, 1.0);
  }

  vec3 ld;
  vec3 sun_c;
  float dw = cloud_light(ld, sun_c);
  vec2 lxz = ld.xz * inversesqrt(max(dot(ld.xz, ld.xz), 0.0001));
  float cosl = dot(dir, ld);
  CloudState cs = cloud_state();
  float sun_vis = smoothstep(-0.05, 0.18, ld.y) * cloud_sun_block(cs);
  float tl = 0.5 * (cloud_plane_thick(hit + lxz * 28.0, time) + cloud_plane_thick(hit + lxz * 70.0, time));
  float ls = exp(-tl * 5.0) * 0.8 + exp(-thick * 2.5) * 0.2;
  float ph = mix(fog_hg(cosl, 0.62), fog_hg(cosl, -0.25), 0.22);
  float lining = fog_hg(max(cosl, 0.0), 0.7) * (1.0 - thick) * (1.0 - cs.rain) * 0.12;
  float powder = mix(1.0, 1.0 - exp(-thick * 7.0), 0.7 * (1.0 - smoothstep(0.6, 0.95, cosl)));

  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  float lu = luma(sky_up);
  vec3 amb_top = (mix(vec3(lu), sky_up, 0.9) * cloud_amb_dim(cs) + 0.004);
  vec3 amb = amb_top * mix(0.3, 1.0, pow(saturate(1.0 - thick), 1.3) * 0.7 + 0.3 * (1.0 - thick));
  vec3 rgb = amb + sun_c * (ls * ph * 0.5 * powder + lining) * sun_vis;
  rgb = cloud_finish(rgb, t, dir, sky, dw, 0.0);
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#else

// Roots of t^2 + 2 b t + c = 0 without cancellation. False when there is no real root.
bool cloud_roots(float b, float c, out float lo, out float hi) {
  float disc = b * b - c;
  lo = 0.0;
  hi = 0.0;
  if (disc < 0.0) {
    return false;
  }
  float q = -(b + (b >= 0.0 ? 1.0 : -1.0) * sqrt(disc));
  float r0 = q;
  float r1 = abs(q) > 0.000001 ? c / q : 0.0;
  lo = min(r0, r1);
  hi = max(r0, r1);
  return true;
}

// Distance range [t0, t1] where the ray crosses the cloud shell: two spheres of radius R + y0 and R + y1 around a point
// CLOUD_EARTH_R under the camera. c is written as (cy - y) (2 R + cy + y), which avoids the cancellation of two huge
// squares in float. False when the ray never crosses it (looking down from below, or only beyond the far limit).
bool cloud_span(vec3 dir, out float t0, out float t1) {
  t0 = 0.0;
  t1 = 0.0;
  if (dir.y < -0.05) {
    return false;
  }
  vec2 sl = cloud_slab();
  float y0 = sl.x;
  float y1 = y0 + sl.y;
  float cy = cameraPosition.y;
  float b = (CLOUD_EARTH_R + cy) * dir.y;
  float ci = (cy - y0) * (2.0 * CLOUD_EARTH_R + cy + y0);
  float co = (cy - y1) * (2.0 * CLOUD_EARTH_R + cy + y1);
  float ilo;
  float ihi;
  float olo;
  float ohi;
  bool hit_i = cloud_roots(b, ci, ilo, ihi);
  bool hit_o = cloud_roots(b, co, olo, ohi);
  if (cy < y0) {
    if (!hit_i || !hit_o) {
      return false;
    }
    t0 = ihi;
    t1 = ohi;
  } else if (cy <= y1) {
    t0 = 0.0;
    t1 = hit_o ? ohi : 0.0;
    if (hit_i && ilo > 0.0) {
      t1 = min(t1, ilo);
    }
  } else {
    if (!hit_o || olo <= 0.0) {
      return false;
    }
    t0 = olo;
    t1 = ohi;
    if (hit_i && ilo > 0.0) {
      t1 = ilo;
    }
  }
  t0 = max(t0, 0.0);
  if (t1 <= t0 || t0 > CLOUD_RANGE_END) {
    return false;
  }
  t1 = min(min(t1, t0 + 1500.0), CLOUD_RANGE_END);
  return true;
}

// Phase value of one multiple scattering octave, 1 is isotropic. k shrinks the asymmetry per octave. A tight forward
// lobe gives the glow around the sun, a wide one the body, a backward one lifts the side facing away. The cap keeps one
// bright texel from blooming after the upsample.
float cloud_phase(float cs, float k) {
  float fwd = mix(fog_hg(cs, 0.60 * k), fog_hg(cs, 0.90 * k), 0.25);
  return min(mix(fwd, fog_hg(cs, -0.35 * k), 0.20), 24.0);
}

// First octave phase: the larger of a very tight peak (the glow around the sun) and a forward lobe, plus a weak
// back lobe. Capped like cloud_phase.
float cloud_phase_p(float cs) {
  float fwd = max(0.5 * fog_hg(cs, 0.88), fog_hg(cs, 0.62));
  return min(fwd + 0.25 * fog_hg(cs, -0.3), 24.0);
}

// Returns premultiplied cloud color in rgb and the transmittance in a (1 means no cloud). sky is sky_radiance(dir) with
// the horizon haze. A coarse pass (a few big steps, weather map only) finds the first cloud along the ray.
// From there the fine pass steps 15 to 40 blocks (longer far away, shorter in dense cloud, longer in empty air) with the
// full density, so lumps of 40 blocks and more are resolved, and ends at 2 percent transmittance. The start is jittered
// per pixel and frame (cloud_ign) and the buffer history resolves it. At every CLOUD_LIGHT_EVERY hit sample the sun optical depth
// (CLOUD_LIGHT_TAPS taps with growing spacing) and the sky optical depth (CLOUD_UP_TAPS taps) are measured and reused
// in between; the light is the octave decay sum of cloud_phase_p and cloud_phase with powder, a warm sun term and a cool
// sky term.
vec4 cloud_main(vec3 dir, vec3 sky) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float t0;
  float t1;
  if (!cloud_span(dir, t0, t1)) {
    return none;
  }
#if CLOUD_DEBUG == 6
  {
    vec3 pm = cameraPosition + dir * (0.5 * (t0 + t1));
    return vec4(vec3(cloud_weather4(pm.xz, frameTimeCounter, true).w * 0.4 + 0.0001), 0.0);
  }
#endif
  vec2 sl = cloud_slab();
  float y1 = sl.x + sl.y;
  float cy = cameraPosition.y;
  bool inside = cy > sl.x && cy < y1;
  float time = frameTimeCounter;
  vec3 org = vec3(cameraPosition.x, cy, cameraPosition.z);
  float jit = cloud_ign();

  float span = t1 - t0;
  float dc = span / float(CLOUD_COARSE_STEPS);
  float t_start = -1.0;
  for (int i = 0; i < CLOUD_COARSE_STEPS; i++) {
    float tc = t0 + (float(i) + jit) * dc;
    vec3 pc = org + dir * tc;
    if (cloud_weather_lod(pc.xz, time, 2).x > 0.002) {
      t_start = max(t0, tc - dc);
      break;
    }
  }
  if (t_start < 0.0) {
    return none;
  }

  vec3 ld;
  vec3 sun_c;
  float dw = cloud_light(ld, sun_c);
  CloudState cs = cloud_state();
  float day = cs.day;
  float nm = mix(CLOUD_NIGHT_THIN, 1.0, day);
  // Night weight of the contrast changes: 0 from the day/night switch up, so dusk keeps its look.
  float nkn = 1.0 - smoothstep(0.0, 0.45, day);
  float nk_lit = nkn * (1.0 - cs.rain);
  float cosl = dot(dir, ld);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y) * cloud_sun_block(cs);
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb_sky = mix(vec3(luma(sky_up)), sky_up, 0.9);
  vec3 amb_top = amb_sky * cloud_amb_dim(cs) + 0.004;
  vec3 amb_low = amb_top;
  vec3 ground = vec3(0.0);
  float golden = cloud_golden(ld.y, dw, cs.rain);
  vec3 moon_c = cloud_moon_color();
  vec3 n_hue = vec3(1.0);
  float n_tw;
  float n_ref = cloud_night_ref(dir, sky, sky_up, n_hue, n_tw);
#if CLOUD_NIGHT_CORE > 0
  float core_k = nkn * (1.0 - dw) * (1.0 - cs.rain);
#endif
  vec3 glow = vec3(0.0);
  if (dw > 0.0) {
    vec3 side = sky_radiance(normalize(vec3(ld.x, 0.12, ld.z)));
    vec3 amb_low_day = mix(amb_sky, side, (0.3 * (1.0 - smoothstep(0.1, 0.5, ld.y)) + 0.35 * golden) * day) * cloud_amb_dim(cs) + 0.004;
    amb_low = mix(amb_low, amb_low_day, dw);
    glow = sun_c * (0.14 * golden * day * mix(0.6, 1.0, 0.5 + 0.5 * cosl));
    ground = vec3(0.22, 0.24, 0.20) * sun_c * (0.5 * max(ld.y, 0.1) * day * (1.0 - 0.7 * cs.rain)) * dw;
  }
  float powder_k = 1.0 - smoothstep(0.6, 0.95, cosl);
  float lp_len = clamp(sl.y / max(ld.y, 0.15), 100.0, 520.0);
  float phv[CLOUD_MS_OCTAVES];
  phv[0] = cloud_phase_p(cosl);
  for (int o = 1; o < CLOUD_MS_OCTAVES; o++) {
    phv[o] = cloud_phase(cosl, exp2(-float(o)));
  }
  const vec3 EXT = vec3(0.96, 1.0, 1.06);
  vec3 cool = mix(CLOUD_P_COOL, vec3(0.62, 0.80, 1.2), 1.0 - smoothstep(0.1, 0.5, ld.y));
  cool = mix(cool, vec3(0.86, 0.72, 1.12), 0.6 * golden);

  float trans = 1.0;
  float od_view = 0.0;
  float od_light = 0.0;
  float od_up = 0.0;
  float dbg_l = 0.0;
  float dbg_u = 0.0;
  float dmax = 0.0;
  int n_lit = 0;
  vec3 acc = vec3(0.0);
  float hit_t = 0.0;
  float tt = t_start + jit * mix(CLOUD_FINE_MIN, CLOUD_FINE_MAX, smoothstep(600.0, CLOUD_STEP_FAR, t_start));
  for (int i = 0; i < CLOUD_FINE_STEPS; i++) {
    if (tt >= t1) {
      break;
    }
    float ds = mix(CLOUD_FINE_MIN, CLOUD_FINE_MAX, smoothstep(600.0, CLOUD_STEP_FAR, tt));
#if CLOUD_QUALITY < 3
    ds *= 1.0 + CLOUD_STEP_JITTER * (fract(jit + 0.7548776662 * float(i + 1)) - 0.5);
#endif
    vec3 p = org + dir * tt;
    float fp = max(tt * CLOUD_PIXEL_ANGLE, 0.35 * ds);
    float hf;
    float skip;
    float d = cloud_density(p, time, fp, 1, hf, skip);
    float cell_w = cloud_cell_w;
    if (inside) {
      d *= smoothstep(0.0, 24.0, tt);
    }
    dmax = max(dmax, d);
    if (d <= 0.0003) {
      tt += ds * min(skip, CLOUD_CLEAR_SKIP);
      continue;
    }
    float dtl = ds * mix(1.0, 0.7, saturate(d / (0.6 * CLOUD_SIGMA)));
    float t_here = tt;
    tt += dtl;
#if CLOUD_NIGHT_CORE > 0
    float dn = core_k * smoothstep(0.15, 0.6, d / CLOUD_SIGMA);
    float ext = d * dtl * nm * (1.0 + (CN_CORE_OPAQUE - 1.0) * dn);
#else
    float ext = d * dtl * nm;
#endif
    float tr = exp(-ext);

    if (ext > 0.01) {
      if (n_lit % CLOUD_LIGHT_EVERY == 0) {
        if (sun_vis > 0.01) {
          od_light = 0.0;
          float s_prev = 0.0;
          for (int k = 0; k < CLOUD_LIGHT_TAPS; k++) {
            float s_k = CLOUD_P_TAP_MIN * pow(lp_len / CLOUD_P_TAP_MIN, (float(k) + 0.25 + 0.5 * jit) / float(CLOUD_LIGHT_TAPS));
            vec3 lp = p + ld * s_k;
            if (cloud_alt(lp) > y1) {
              break;
            }
            float tap_hf;
            float tap_skip;
            od_light += 1.0 * cloud_density(lp, time, fp, 0, tap_hf, tap_skip) * (s_k - s_prev);
            s_prev = s_k;
          }
        }
        od_up = 0.0;
        float h_prev = 0.0;
        for (int k = 0; k < CLOUD_UP_TAPS; k++) {
          float h_k = 30.0 * pow(8.0, (float(k) + 0.25 + 0.5 * jit) / float(CLOUD_UP_TAPS));
          float up_hf;
          float up_skip;
          od_up += cloud_density(p + vec3(0.0, h_k, 0.0), time, fp, 0, up_hf, up_skip) * (h_k - h_prev);
          h_prev = h_k;
        }
      }
      n_lit++;
    }
    // Crevices: two short sun taps (6 and 14 blocks) and one short up tap (9 blocks) with the full density, measured at
    // every hit sample near the camera, so the gaps between bumps go grey and the bump tops stay bright.
    float od_short = 0.0;
    float od_ao = 0.0;
#if CLOUD_QUALITY >= 3
    if (fp < 10.0) {
#else
    if (CLOUD_SHORT_TAPS > 0 && fp < 10.0) {
#endif
      float sh_hf;
      float sh_skip;
      if (sun_vis > 0.01) {
        od_short = 1.3 * (cloud_density(p + ld * 6.0, time, fp, 1, sh_hf, sh_skip) * 6.0 +
                          cloud_density(p + ld * 14.0, time, fp, 1, sh_hf, sh_skip) * 8.0);
      }
      od_ao = cloud_density(p + vec3(0.0, 9.0, 0.0), time, fp, 1, sh_hf, sh_skip) * 9.0;
    }
    float odl = (od_light + od_short) * nm * (1.0 + 0.6 * (1.0 - smoothstep(0.0, 0.5, hf))) * (1.0 + 0.5 * nkn);
    float od = odl + 0.5 * ext;

    vec3 ls = vec3(0.0);
    float a_k = 1.0;
    float b_k = 1.0;
    float pwr = 1.0 - exp(-2.0 * ext - 30.0 * d);
    for (int o = 0; o < CLOUD_MS_OCTAVES; o++) {
      float pwd = o < 2 ? mix(1.0, pwr, (o == 0 ? 0.75 : 0.35) * powder_k) : 1.0;
      ls += a_k * phv[o] * pwd * exp(-b_k * od * EXT);
      a_k *= CLOUD_P_MS_A;
      b_k *= CLOUD_P_MS_B;
    }
    float thin = 1.0 - smoothstep(0.08, 0.6, d / CLOUD_SIGMA);
    float base_k = mix(0.33, 1.0, smoothstep(0.0, 0.5, hf));
    ls *= base_k * (1.0 + 0.3 * smoothstep(0.4, 1.0, hf));
    vec3 rim_c = mix(sun_c, vec3(luma(sun_c)), 0.35 * nk_lit);
    vec3 rim = rim_c * ((1.4 * CLOUD_RIM * min(phv[0], 8.0) + (1.0 - day) * (6.0 - 4.5 * nkn + 3.0 * nk_lit * min(phv[0], 8.0))) * thin * exp(-0.3 * odl));
    rim *= 1.0 + CLOUD_CELL_RIM * cell_w;
#if CLOUD_NIGHT_CORE > 0
    rim *= 1.0 + CN_CORE_RIM * core_k * thin;
#endif
    vec3 deep = sun_c * (0.05 * exp(-0.1 * odl));
    float sky_occ = mix(0.3, 1.0, exp(-0.3 * (od_up + 2.5 * od_ao)));
    vec3 amb = mix(amb_low, amb_top, pow(hf, 0.8)) * mix(cool, vec3(1.0), sky_occ * sky_occ) * (sky_occ * CLOUD_AMBIENT * 1.1 * base_k) +
               ground * ((1.0 - hf) * 0.6 * exp(-0.12 * od_up)) + glow * pow(1.0 - hf, 1.5);
    if (dw < 1.0) {
      float fl_k = mix(0.15, 0.45, hf) * (1.0 - 0.45 * nkn);
      fl_k = mix(fl_k, max(fl_k, CN_FLOOR * mix(0.6, 1.0, hf) / 0.733), nkn * (1.0 - cs.rain));
      vec3 fl_hue = mix(vec3(0.62, 0.74, 1.0), n_hue * 0.733, nkn * CN_TINT * (1.0 - 0.5 * cs.rain));
      vec3 amb_n = max(amb, fl_hue * ((n_ref + 0.004) * fl_k));
      amb_n += moon_c * (1.0 - nkn * mix(CN_CUT, 0.5, cs.rain)) * (CLOUD_MOON_AMBIENT * sky_occ + 0.6 * smoothstep(0.35, 1.0, hf) * sky_occ);
      amb = mix(amb_n, amb, dw);
    }
    amb *= mix(0.7, 1.5, thin) * (1.0 - 0.3 * cs.rain * (1.0 - hf)) * mix(mix(vec3(1.0), vec3(0.86, 0.94, 1.1), thin), vec3(1.0), smoothstep(0.0, 0.4, hf));
    amb *= 1.0 + CLOUD_STORM_COOL * cs.storm;
    float cn_k = nkn * (1.0 - dw) * (1.0 - cs.rain);
    float rim_l = luma(rim);
    rim *= cn_k > 0.0 ? mix(1.0, pow(1.0 + pow(rim_l / ((CN_EDGE - 1.0) * luma(amb) + 0.001), 2.0), -0.5), cn_k) : 1.0;
    vec3 l = amb + sun_vis * (sun_c * ls * (CLOUD_LIGHT_GAIN * (1.0 + 0.8 * nk_lit)) + rim + deep);
#if CLOUD_NIGHT_CORE > 0
    l *= 1.0 - (1.0 - CN_CORE_BODY) * core_k * smoothstep(CN_CORE_BODY_FROM, CN_CORE_BODY_TO, d / CLOUD_SIGMA);
    l *= mix(1.0, pow(1.0 + pow(luma(l) / (CN_CORE_KNEE * (CN_CAP_LIT * n_ref + 0.004)), 3.0), -1.0 / 3.0), core_k);
#endif
    l = mix(l, vec3(luma(l) * 0.85), CLOUD_THICK_GREY * (1.0 - 0.7 * nkn * (1.0 - dw)) * saturate(d / CLOUD_SIGMA) * saturate(odl * 0.25));
    l = mix(l, n_hue * luma(l), nkn * (1.0 - dw) * CN_TINT * (1.0 - cs.rain));
    acc += trans * (1.0 - tr) * l;
    if (hit_t == 0.0) {
      hit_t = t_here;
      dbg_l = exp(-odl);
      dbg_u = sky_occ;
    }
    od_view += ext;
    trans *= tr;
    if (trans < CLOUD_STOP) {
      acc += trans * l;
      trans = 0.0;
      break;
    }
  }
  float a = 1.0 - trans;
  if (a < 0.003) {
    return none;
  }
#if CLOUD_DEBUG == 1
  return vec4(vec3(saturate(dmax / CLOUD_SIGMA)) * 0.2 + 0.0001, 0.0);
#elif CLOUD_DEBUG == 2
  return vec4(vec3(saturate(od_view * 0.1)) * 0.2 + 0.0001, 0.0);
#elif CLOUD_DEBUG == 7
  return vec4(vec3(dbg_l) * 0.4 + 0.0001, 0.0);
#elif CLOUD_DEBUG == 8
  return vec4(vec3(dbg_u) * 0.4 + 0.0001, 0.0);
#endif
  vec3 rgb0 = acc / a;
  // Soft shoulder: above a luma of 1 the cloud colour is compressed, so lit tops keep a gradation instead of clipping to white.
  // The golden weight measures the largest channel instead of the luma, so a warm colour is compressed as a whole and
  // does not clip its red channel to white.
  float lm0 = mix(luma(rgb0), max(rgb0.r, max(rgb0.g, rgb0.b)), golden);
  rgb0 *= lm0 > 1.0 ? (1.0 + 0.9 * (1.0 - exp(-(lm0 - 1.0) / 0.9))) / lm0 : 1.0;
  float core = saturate(luma(rgb0) / (3.0 * luma(sky) + 0.02));
  vec3 rgb = cloud_finish(rgb0, (hit_t > 0.0 ? hit_t : t0) * mix(0.55, 0.3, core), dir, sky, dw, 1.0);
  rgb *= 1.0 + 0.5 * cs.rain_k * (1.0 - smoothstep(0.02, 0.3, dir.y));
  float fade_k = nkn * (1.0 - dw);
  float fade = smoothstep(-0.02, mix(0.02, 0.1, fade_k), dir.y) * (1.0 - smoothstep(mix(CLOUD_FADE_START, 0.55 * CLOUD_RANGE_END, fade_k), CLOUD_RANGE_END, hit_t));
  return vec4(rgb * a * fade, 1.0 - a * fade);
}

#endif

// Weather state of the thin layers: x is the altocumulus amount, y the cirrus amount (0 to 1). CLOUDS_AMOUNT sets clear
// (1: little alto, much cirrus), fair (2) or overcast (3: a closed alto sheet, cirrus mostly hidden). Two slow waves
// (periods of 1800 s and 720 s, both divide the 3600 s wrap of frameTimeCounter) vary the mix over time. Rain removes both;
// the main deck is the rain and overcast cloud. The cumulus coverage itself stays in cloud_weather, so shadows are unchanged.
vec2 cloud_thin_mix() {
  float t = frameTimeCounter;
  float mood = 0.5 + 0.3 * sin(t * 0.0034907 + 0.7) + 0.2 * sin(t * 0.0087266 + 2.9);
  float alto = CLOUDS_AMOUNT == 1 ? 0.2 : (CLOUDS_AMOUNT == 2 ? 0.45 : 0.4);
  float cir = CLOUDS_AMOUNT == 1 ? 0.35 : (CLOUDS_AMOUNT == 2 ? 0.06 : 0.0);
  alto *= mix(0.45, 1.25, mood);
  cir *= mix(1.2, 0.6, mood);
  return clamp(vec2(alto, cir) * (1.0 - cloud_state().rain_k), 0.0, 1.0);
}

// High cirrus: one plane, a curl warp (finite difference of a value noise) bends the coordinates, then one fibre density
// stretched along the wind. Premultiplied like cloud_main.
vec4 cloud_cirrus_t(vec3 dir, vec3 sky, float time) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float ay = dir.y;
  float amt = cloud_thin_mix().y;
  if (ay < 0.08 || amt < 0.02) {
    return none;
  }
  float h = cloud_base_y() + CLOUD_CIRRUS_Y - cameraPosition.y;
  if (h <= 0.0) {
    return none;
  }
  float t = h / ay;
  vec2 q = CLOUD_R15 * (cameraPosition.xz + dir.xz * t + cloud_wind(time * 1.6));
  vec2 c0 = q * (1.0 / 1300.0) + vec2(1.7, 9.2);
  float n0 = cloud_vnoise2(c0);
  vec2 curl = vec2(cloud_vnoise2(c0 + vec2(0.0, 0.1)) - n0, n0 - cloud_vnoise2(c0 + vec2(0.1, 0.0))) * 10.0;
  q += curl * 520.0;
  float fx = q.x / 2800.0;
  float fy = q.y / 520.0;
  float n = 0.6 * cloud_vnoise2(vec2(fx + 1.3, fy)) + 0.4 * cloud_vnoise2(vec2(fx * 2.7 + 3.7, fy * 2.3));
  float cov = smoothstep(0.55, 0.78, cloud_vnoise2(q * (1.0 / 4200.0) + vec2(6.3, 2.1)));
  float thr = 0.74 - 0.14 * amt;
  float a = smoothstep(thr, thr + 0.2, n) * cov * 0.16 * smoothstep(0.08, 0.2, ay);
  if (a < 0.004) {
    return none;
  }
  vec3 ld;
  vec3 sun_c;
  float dw = cloud_light(ld, sun_c);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y);
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb = mix(vec3(luma(sky_up)), sky_up, 0.85) * 0.9 + 0.004;
  float ph = 0.5 + 0.3 * min(fog_hg(dot(dir, ld), 0.4), 5.0);
  vec3 rgb = amb + sun_c * (sun_vis * ph * 0.55);
  rgb = cloud_finish(rgb, min(t, 2500.0), dir, sky, dw, 0.0);
  return vec4(rgb * a, 1.0 - a);
}

// Altocumulus sheet: one plane above the main deck, small lobes from one tap of the shape texture (150 and 300 block cells)
// cut by a patchy coverage, so the sheet has gaps. Thick lobes shade themselves, thin edges glow. Tiers 1 and 2 only.
vec4 cloud_alto_t(vec3 dir, vec3 sky, float time) {
  vec4 none = vec4(0.0, 0.0, 0.0, 1.0);
  float ay = dir.y;
  float amt = cloud_thin_mix().x;
  if (ay < 0.06 || amt < 0.03) {
    return none;
  }
  float h = cloud_base_y() + CLOUD_ALTO_Y - cameraPosition.y;
  if (h <= 0.0) {
    return none;
  }
  float t = h / ay;
  vec2 q = CLOUD_R15 * (cameraPosition.xz + dir.xz * t + cloud_wind(time * 1.25));
  vec4 sh = textureLod(cloud_shape3d, vec3(q.x * 2.0, time * (1200.0 / 3600.0), q.y * 2.0) / CLOUD_SHAPE_PERIOD, 0.0);
  float pc = 0.6 * cloud_vnoise2(q * (1.0 / 2600.0) + vec2(4.1, 7.7)) + 0.4 * cloud_vnoise2(q * (1.0 / 950.0) + vec2(1.3, 2.9));
  float fine = textureLod(cloud_shape3d, vec3(q.x * 7.0, time * (1200.0 / 3600.0) + 37.0, q.y * 7.0) / CLOUD_SHAPE_PERIOD, 0.0).a;
  float x = mix(sh.a, sh.b, 0.3) + 0.45 * (fine - 0.55) + 1.1 * (pc - (0.8 - 0.33 * amt));
  float dd = smoothstep(0.50, 0.86, x);
  float a = dd * 0.55 * smoothstep(0.06, 0.18, ay) * (1.0 - smoothstep(2800.0, 4200.0, t));
  if (a < 0.004) {
    return none;
  }
  vec3 ld;
  vec3 sun_c;
  float dw = cloud_light(ld, sun_c);
  float sun_vis = smoothstep(-0.05, 0.18, ld.y);
  vec3 sky_up = sky_radiance(vec3(0.0, 1.0, 0.0));
  vec3 amb = mix(vec3(luma(sky_up)), sky_up, 0.9) * CLOUD_P_COOL * mix(0.85, 0.65, dd) + 0.004;
  float ph = 0.45 + 0.3 * min(fog_hg(dot(dir, ld), 0.5), 6.0);
  vec3 rgb = amb + sun_c * (sun_vis * ph * mix(0.55, 0.4, dd));
  rgb = cloud_finish(rgb, min(t, 3000.0), dir, sky, dw, 0.0);
  return vec4(rgb * a, 1.0 - a);
}

// The thin layers fade between the old and the new time base at the frameTimeCounter wrap, like the main layer.
vec4 cloud_cirrus(vec3 dir, vec3 sky) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, frameTimeCounter);
  if (k >= 1.0) {
    return cloud_cirrus_t(dir, sky, frameTimeCounter);
  }
  vec4 acc = vec4(0.0);
  for (int i = 0; i < 2; i++) {
    acc += (i == 0 ? 1.0 - k : k) * cloud_cirrus_t(dir, sky, i == 0 ? frameTimeCounter + 3600.0 : frameTimeCounter);
  }
  return acc;
}

vec4 cloud_alto(vec3 dir, vec3 sky) {
  float k = smoothstep(0.0, CLOUD_WRAP_FADE, frameTimeCounter);
  if (k >= 1.0) {
    return cloud_alto_t(dir, sky, frameTimeCounter);
  }
  vec4 acc = vec4(0.0);
  for (int i = 0; i < 2; i++) {
    acc += (i == 0 ? 1.0 - k : k) * cloud_alto_t(dir, sky, i == 0 ? frameTimeCounter + 3600.0 : frameTimeCounter);
  }
  return acc;
}

// Returns premultiplied cloud color in rgb and the transmittance in a (1 means no cloud): the volume in front of the
// wisps.
vec4 cloud_layer(vec3 dir, vec3 sky) {
  vec4 c = cloud_main(dir, sky);
  if (c.a < 0.02) {
    return c;
  }
  vec4 w = cloud_cirrus(dir, sky);
#if CLOUD_QUALITY > 0
  vec4 a = cloud_alto(dir, sky);
  w = vec4(a.rgb + a.a * w.rgb, a.a * w.a);
#endif
  return vec4(c.rgb + c.a * w.rgb, c.a * w.a);
}

#endif

#if !defined(CLOUDS_ACTIVE) || CLOUD_SHADOWS == 0
float cloud_shadow_at(vec3 rel, float max_s) {
  return 1.0;
}

float cloud_shadow_opacity(vec3 rel) {
  return 0.0;
}

float cloud_ground_shadow(vec3 rel) {
  return 1.0;
}
#endif

#endif

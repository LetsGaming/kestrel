#ifndef INCLUDE_CLOUDS_CONFIG
#define INCLUDE_CLOUDS_CONFIG 1

// Tuning constants and quality tiers of the clouds.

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
// Ragged bottoms, all in blocks and the same in every weather, so a thin rain deck is dented as much as a thick layer.
// Roll, noise and fine are the full spans by which the base moves down or up: between clouds (550 blocks), within a cloud
// (230 blocks) and in small shreds (85 blocks). Drop is how far a bottom can hang below the slab base; the march starts
// there, so it must be larger than half the sum of the three spans plus CLOUD_BASE_SHIFT. Hang thin is the density left in
// the lowest hanging parts, and hang blocks the height over which they thin out, so they read as wisps and not as lumps.
const float CLOUD_BASE_ROLL = 90.0;
const float CLOUD_BASE_NOISE = 60.0;
const float CLOUD_BASE_FINE = 26.0;
const float CLOUD_BASE_DROP = 130.0;
const float CLOUD_HANG_THIN = 0.45;
const float CLOUD_HANG_BLOCKS = 50.0;
const float CLOUD_ZENITH_GAP = 0.35;
const float CLOUD_DECK_STREAK = 0.8;

// Density and edges. Sigma is the extinction per block at full density. The pixel angle is the width of one cloud buffer
// pixel (the detail octaves fade out by it) at the reference screen height and the reference projection scale (a vertical
// field of view of 70 degrees); march.glsl scales it to the real ones. Crisp and soft are the width of the final contrast
// ramp at the top and at the base of a cloud.
const float CLOUD_SIGMA = 0.045;
const float CLOUD_REF_HEIGHT = 1440.0;
const float CLOUD_REF_PROJ = 1.428148;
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
const float CLOUD_CLEAR_SKIP = 2.0;
#else
// Fast tier (CLOUD_QUALITY 1): one ray per 4 by 4 screen pixels (CLOUD_BUF_DIV in sky/clouds.glsl and the size of colortex9 in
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

// Cheaper march of the sky map pass: half the sun taps, one sky tap, light reused longer, longer fine steps, no crevice
// taps. The range and the fade stay those of the tier. Each macro replaces the tier constant of that name from here on.
#if defined(SKYMAP_PASS) && SKYMAP_DEV_CLOUDS > 0 && CLOUD_QUALITY > 0
const int CLOUD_SKY_LIGHT_TAPS = (CLOUD_LIGHT_TAPS + 1) / 2;
const int CLOUD_SKY_LIGHT_EVERY = CLOUD_LIGHT_EVERY + 1;
const float CLOUD_SKY_FINE_MIN = CLOUD_FINE_MIN * 1.5;
const float CLOUD_SKY_FINE_MAX = CLOUD_FINE_MAX * 1.25;
#define CLOUD_LIGHT_TAPS CLOUD_SKY_LIGHT_TAPS
#define CLOUD_LIGHT_EVERY CLOUD_SKY_LIGHT_EVERY
#define CLOUD_FINE_MIN CLOUD_SKY_FINE_MIN
#define CLOUD_FINE_MAX CLOUD_SKY_FINE_MAX
#define CLOUD_UP_TAPS 1
#define CLOUD_NO_SHORT_TAPS 1
#if SKYMAP_DEV_CLOUDS >= 2
#define CLOUD_NO_DETAIL 1
#endif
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

// Thin layers. Alto and cirrus are the heights of the two thin layers above the main cloud base.
const float CLOUD_ALTO_Y = 520.0;
const float CLOUD_CIRRUS_Y = 1100.0;

#endif

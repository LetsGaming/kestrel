// Options for the Iris shader settings screen. Include this file exactly once per program, before every other
// include. It has no include guard on purpose: Iris only treats defines outside conditionals as options.

// Lighting
#define LIGHT_SUN_INTENSITY 1.0 //[0.5 0.75 1.0 1.25 1.5 2.0]
#define LIGHT_AMBIENT_INTENSITY 1.25 //[0.5 0.75 1.0 1.25 1.5 2.0]
#define LIGHT_BLOCK_INTENSITY 1.0 //[0.5 0.75 1.0 1.25 1.5 2.0]
#define HELD_LIGHT 1 //[0 1]
#define LIGHT_CONTRAST 2 //[0 1 2]
#define SHADE_TINT 1 //[0 1 2]
#define SHADOW_BOUNCE 1 //[0 1]
#define LOWSUN_FILL 2 //[0 1 2]
#if LOWSUN_FILL == 2
#define LOWSUN_SUN_GAIN 0.65
#define LOWSUN_AMB_GAIN 1.0
#define LOWSUN_WARM 1.0
#define LOWSUN_CLOUD_DIM 0.22
#else
#define LOWSUN_SUN_GAIN 0.3
#define LOWSUN_AMB_GAIN 0.5
#define LOWSUN_WARM 0.6
#define LOWSUN_CLOUD_DIM 0.1
#endif
#define FOLIAGE_SSS 1 //[0 1]
#define EMITTER_GLOW 1 //[0 1 2]

// Sky and clouds
#define FOG_DENSITY 1.0 //[0.0 0.5 1.0 1.5 2.0 3.0 4.0 6.0]
#define HAZE_START 64 //[0 32 48 56 64 80 96 128 256]
#define HORIZON_FOG 0.75 //[0.0 0.25 0.5 0.75 1.0 1.5 2.0]
#define HAZE_KEEP_COLOR 1.0 //[0.0 0.25 0.5 0.75 1.0]
#define LOD_RANGE_HINT 2048 //[512 1024 1536 2048 3072 4096]
#define CLOUDS_HEIGHT 0 //[0 96 112 128 144 160 176 192 208 224 240 256 288 320 352 384 416 448 480 512]
#define CLOUDS_LIFT_TALL 0 //[0 1]
#define CLOUD_SHADOWS 1 //[0 1 2]
#define CLOUD_SHADOW_REACH 0 //[0 1 2]
#define CLOUD_SHADOW_MAP 1 //[0 1 2]
#define CLOUD_SHADOW_STRENGTH 0.6 //[0.3 0.45 0.6 0.75 0.9]
#define CLOUDS_AMOUNT 2 //[0 1 2 3]
#define CLOUD_OCTAVES 3 //[2 3 4]
#define CLOUD_QUALITY 1 //[0 1 2 3]
#define CLOUD_DENOISE 1 //[0 1]
#define CLOUD_CELL_DETAIL 1 //[0 1 2]
#define CLOUD_TWILIGHT_BLEND 1 //[0 1]
#define CLOUD_NIGHT_LOOK 1 //[0 1 2]
#define SKYMAP_AMORTIZE 1 //[0 1]
#define CLOUD_SUN_TINT 0.6 //[0.0 0.4 0.6 0.8 1.0 1.2 1.6 2.0 2.5]
#define CLOUD_SUN_STRENGTH 0.8 //[0.4 0.6 0.8 1.0 1.4 2.0]
#define SUNSET_WARMTH 1.0 //[0.0 0.5 1.0 1.5]
#define SUN_GOLDEN_TINT 1 //[0 1 2]
#if SUN_GOLDEN_TINT == 0
#define SUN_GOLDEN_COLOR vec3(1.0, 0.55, 0.25)
#elif SUN_GOLDEN_TINT == 1
#define SUN_GOLDEN_COLOR vec3(1.0, 0.6, 0.32)
#else
#define SUN_GOLDEN_COLOR vec3(1.0, 0.66, 0.4)
#endif

// Water
#define WATER_QUALITY 1 //[0 1]
#define WATER_WAVE_STRENGTH 1.0 //[0.5 1.0 1.5]
#define WATER_CLARITY 1.0 //[0.5 1.0 1.5 2.0]
#define WATER_REFRACTION 1.0 //[0.0 0.5 1.0 1.5]
#define REFLECTIONS 1 //[0 1 2]
#define REFLECT_SKY_FIX 0 //[0 1]
#define REFLECT_EDGE_SOFT 1 //[0 1]
#define WATER_SWIRL_CALM 1 //[0 1]
#define WATER_SAT_NEAR 0.15 //[0.0 0.15 0.3]
#define UNDERWATER_DISTORT 2 //[0 1 2]
#define UNDERWATER_WINDOW 2 //[0 1 2]
#define UNDERWATER_RIPPLE 1.0 //[0.0 0.5 1.0 1.5]
#define UNDERWATER_MIRROR 3 //[0 1 2 3 4]
#define UNDERWATER_CAUSTICS 1 //[0 1]
#define UNDERWATER_VIS 1 //[0 1 2]
#define UNDERWATER_CONSISTENT 1 //[0 1]
#define UNDERWATER_DEPTH_TINT 0 //[0 1]
#define UNDERWATER_CAUSTIC_GAIN 1.0 //[0.5 1.0 1.5]
#define UNDERWATER_MAP_SMOOTH 1 //[0 1]
#define UNDERWATER_WETLENS 0 //[0 1]
#define UNDERWATER_WINDOW_FILTER 0 //[0 1]
#define UNDERWATER_MAP_RES 256 //[256 512]
#define UNDERWATER_FOG_MODEL 0 //[0 1]
#define WATER_FOAM 1 //[0 1]
#define WATER_FAR_TEXTURE 1 //[0 1]
#define WATER_FAR_SWELL_CHUNK 0 //[0 1]
#define WATER_SEAM_FIX 0 //[0 1]
#define LODW_STABLE 0 //[0 1]
#define WATER_GLINT_STABLE 1 //[0 1]
#define WATER_HANDOVER_SOFT 1 //[0 1]
#define WATER_HANDOVER_FIX 0 //[0 1 2]
#define WATER_GRAZING_FIX 0 //[0 1 2]
#define LODW_PROBE 0 //[0 1 2 3 4 5 6 7]
#define GLASS_REFLECTIONS 0 //[0 1]

// Weather
#define WETNESS_QUALITY 1 //[0 1 2]
#define PUDDLE_AMOUNT 1.0 //[0.5 1.0 1.5]
#define RAIN_STYLE 1 //[0 1]
#define PUDDLE_LOOK 1 //[0 1]
#define RAIN_SKY_TINT 1 //[0 1 2]
#define RAIN_RING_SOFT 1 //[0 1]
#define LIGHTNING_FLASH 0 //[0 1 2]
#define FOLIAGE_WAVING 1 //[0 1 2]
#define FOLIAGE_WAVE_SPEED 1.0 //[0.5 0.75 1.0 1.25 1.5]

// Image and post
#define GRADE_EXPOSURE 1.0 //[0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.25 1.5 1.75 2.0]
#define GRADE_FILM 1 //[0 1]
#define GRADE_TOE 0.35 //[0.0 0.1 0.2 0.35 0.5 0.7 1.0]
#define BLOOM_INTENSITY 0.25 //[0.0 0.25 0.5 0.75 1.0]
#define BLOOM_QUALITY 1 //[1 2]
#define AO_QUALITY 1 //[0 1 2]
#define AO_STRENGTH 1.0 //[0.5 0.75 1.0 1.25]
#define AO_BLOCK_WEIGHT 0.0 //[0.0 0.25 0.5]
#define TEXTURE_SOFTNESS 0.45 //[0.0 0.15 0.3 0.45 0.6]
#define GRADE_DESAT 0.6 //[0.0 0.2 0.4 0.6 0.8 1.0]
#define GRADE_SATURATION 1.1 //[0.6 0.8 0.9 1.0 1.1 1.2 1.4]
#define GRADE_SRGB 0 //[0 1]
#define GRADE_DITHER 1 //[0 1]

// Shadows
#define SHADOW_QUALITY 1536 //[1024 1536 2048]
#define SHADOW_DISTANCE 128 //[64 96 128 160 192]
#define SHADOW_FADE_START 80 //[50 55 60 65 70 75 80]
#define SHADOW_FILTER_TAPS 6 //[4 6]
#define SHADOW_SOFTNESS 0 //[0 1 2]
#define SHADOW_FILTER 0 //[0 1]
#define SHADOW_RECEIVER_BIAS 0 //[0 1]
#define SHADOW_DISTORT_K 30 //[30 40 50]
#define CONTACT_SHADOWS 0 //[0 1]
#define FAR_SHADE 1 //[0 1 2]
#define SHADOW_ENTITIES 0 //[0 1]
#define SHADOW_BLOCK_ENTITIES 0 //[0 1]

// Advanced
#define COMPAT_LABPBR 0 //[0 1]
#define COMPAT_NAN_GUARD 1 //[0 1]
#define COMPAT_SHADOW_MANUAL_COMPARE 0 //[0 1]
#define NOISE_BLUE_TEXTURE 1 //[0 1]
#define PROFILE_ID 2 //[0 1 2 3 4]
#define DEBUG_VIEW 0 //[0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 29 30 31 32 33 34 35 36 37]
#define GOLEM_EYE_PROBE 0 //[0 1]
#define EYES_FIX 0 //[0 1 2 3]
#define EYES_ARM 0 //[0 1 2 3 4]
#define EYES_GLOW 1 //[0 1]
#define EYES_GLOW_GAIN 1.50 //[0.25 0.35 0.50 0.75 1.00 1.50 2.00]
#define HAND_DEBUG 0 //[0 1 2 3 4 5 6 7 8 9 10 11 12 13]
#define HAND_OPAQUE_FIX 1 //[0 1]
#define LITEMATICA_FIX 1 //[0 1]

// Profile ladder stubs. PROFILE_ID is 0 Low, 1 Lean, 2 Balanced, 3 High, 4 Ultra. No option has a measured cost
// yet, so the presets only set PROFILE_ID. Defines that a preset changes get their guards here.
#if PROFILE_ID == 0
#elif PROFILE_ID == 1
#elif PROFILE_ID == 3
#elif PROFILE_ID == 4
#endif

// Sky and night
#define NIGHT_BRIGHTNESS 1.0 //[0.5 0.75 1.0 1.5 2.0]
#define NIGHT_MOON_LIGHT 2 //[0 1 2]
#define SKY_STARS 1 //[0 1]
#define SUN_AND_MOON_SIZE 1.0 //[0.5 0.75 1.0 1.5 2.0]

// Nether and End. NETHER_ATMOSPHERE: 0 flat vanilla-like fog, 1 analytic layers, 2 plus bloom haze (recommended), 3 plus the march with history (optional, in no profile).
#define NETHER_ATMOSPHERE 2 //[0 1 2 3]
#define NETHER_EMBERS 0 //[0 1]
#define NETHER_SHIMMER 0 //[0 1]
// Strength of every visible Nether atmosphere term (lava glow in the air, ash body, low haze, bloom haze, volume light). 1.0 is the tuned look.
#define NETHER_INTENSITY 1.0 //[0.5 1.0 1.5]
#define END_SKY 1 //[0 1]
#define END_STARS 2 //[0 1 2]
#define END_KEY_LIGHT 2 //[0 1 2]
#define END_HERO_GLOW 1 //[0 1]
#define END_FOG 1 //[0 1 2]
#define END_AIR 0 //[0 1 2 3]
#define DIMVOL_SMOOTH 1 //[0 1 2]

// Post: anti-aliasing, exposure and grade candidates
#define TAA_ENABLED 0 //[0 1]
#define TAA_BLEND 0.15 //[0.08 0.1 0.15 0.2 0.3]
#define TAA_SHARPEN 0.15 //[0.0 0.1 0.15 0.25 0.4]
#define AA_FXAA 0 //[0 1]
#define EXPOSURE_MODE 0 //[0 1]
#define EXPOSURE_BIAS 0.0 //[-1.0 -0.5 0.0 0.5 1.0]
#define EXPOSURE_ADAPT_TIME 0.8 //[0.4 0.8 1.5 3.0]
#define EXPOSURE_NIGHT_GAIN 3.2 //[1.0 1.5 2.0 2.3 3.0 3.2 4.0 5.0]
#define EXPOSURE_FLOOR 0.0025 //[0.0 0.001 0.0025 0.005 0.01]
#define GRADE_CURVE 0 //[0 1]
#define GRADE_SHADE 0.0 //[0.0 0.33 0.5 0.66 0.8]
#define GRADE_VIBRANCE 1.1 //[1.0 1.05 1.1 1.2]
#define GRADE_COMPRESS 0.6 //[0.0 0.3 0.6 1.0]

// Colored block light (Overworld only; see docs/COLORED_LIGHT.md)
#define COLORED_LIGHT_ENABLE 1 //[0 1]
#define COLORED_LIGHT_SATURATION 1.0 //[0.5 0.7 0.85 1.0 1.2]
#define COLORED_LIGHT_RANGE 15 //[8 10 12 15]
#define COLORED_LIGHT_DISTANCE 48 //[32 48 64]
#define COLORED_LIGHT_QUALITY 0 //[0 1]
#define LIGHT_SHADOWS 0 //[0 1]

// Volumetric light (Overworld only; see docs/state/helpers/vl.md)
#define VL_QUALITY 1 //[0 1 2]
#define VL_DENSITY 1.0 //[0.5 1.0 1.5 2.0]
#define VL_TWILIGHT 0 //[0 1 2]


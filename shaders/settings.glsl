// Options for the Iris shader settings screen. Include this file exactly once per program, before every other
// include. It has no include guard on purpose: Iris only treats defines outside conditionals as options.
// The options between the two markers come from tools/options.mjs: edit that file, not this block.

// BEGIN generated options
// Lighting
#define LIGHT_SUN_INTENSITY 1.5 //[0.5 0.75 1.0 1.25 1.5 2.0]
#define LIGHT_AMBIENT_INTENSITY 1.0 //[0.5 0.75 1.0 1.25 1.5 2.0]
#define LIGHT_BLOCK_INTENSITY 1.0 //[0.5 0.75 1.0 1.25 1.5 2.0]
#define HELD_LIGHT 1 //[0 1]
#define FOLIAGE_SSS 1 //[0 1]
#define EMITTER_GLOW 1 //[0 1 2]

// Sky and clouds
#define FOG_DENSITY 1.0 //[0.0 0.5 1.0 1.5 2.0 3.0 4.0 6.0]
#define HAZE_START 64 //[0 32 48 56 64 80 96 128 256]
#define HORIZON_FOG 0.75 //[0.0 0.25 0.5 0.75 1.0 1.5 2.0]
#define LOD_RANGE_HINT 2048 //[0 512 1024 1536 2048 3072 4096]
#define CLOUDS_HEIGHT 0 //[0 96 112 128 144 160 176 192 208 224 240 256 288 320 352 384 416 448 480 512]
#define CLOUD_SHADOWS 1 //[0 1 2]
#define CLOUD_SHADOW_STRENGTH 0.3 //[0.3 0.45 0.6 0.75 0.9]
#define CLOUDS_AMOUNT 2 //[0 1 2 3]
#define CLOUD_QUALITY 1 //[0 1 2 3]

// Water
#define WATER_QUALITY 1 //[0 1]
#define WATER_WAVE_STRENGTH 1.0 //[0.5 1.0 1.5]
#define WATER_WAVE_SPEED 0.7 //[0.5 0.7 1.0 1.5]
#define WATER_CLARITY 1.0 //[0.5 1.0 1.5 2.0]
#define WATER_REFRACTION 1.0 //[0.0 0.5 1.0 1.5]
#define REFLECTIONS 1 //[0 1 2]
#define WATER_SAT_NEAR 0.15 //[0.0 0.15 0.3]
#define UNDERWATER_DISTORT 0 //[0 1]
#define UNDERWATER_WINDOW 7 //[6 7]
#define UNDERWATER_SURFACE 1 //[0 1 2]
#define UNDERWATER_COMFORT 0 //[0 1]
#define UNDERWATER_SURFACE_MOTION 1 //[0 1 2]
#define UNDERWATER_RIPPLE 1.0 //[0.0 0.5 1.0 1.5]
#define UNDERWATER_MIRROR 1 //[0 1]
#define UNDERWATER_CAUSTICS 1 //[0 1]
#define UNDERWATER_VIS 2 //[0 1 2]
#define UNDERWATER_CAUSTIC_GAIN 0.5 //[0.5 1.0 1.5]
#define UNDERWATER_WETLENS 0 //[0 1]
#define WATER_FOAM 1 //[0 1]
#define WATER_FAR_TEXTURE 1 //[0 1]
#define GLASS_REFLECTIONS 0 //[0 1]

// Weather
#define WETNESS_QUALITY 1 //[0 1 2]
#define PUDDLE_AMOUNT 1.0 //[0.5 1.0 1.5]
#define RAIN_STYLE 1 //[0 1]
#define RAIN_SKY_TINT 1 //[0 1 2]
#define LIGHTNING_FLASH 0 //[0 1 2]
#define DRIFT_SAND_SNOW 1 //[0 1 2]
#define FOLIAGE_WAVING 1 //[0 1 2]
#define FOLIAGE_WAVE_SPEED 0.75 //[0.5 0.75 1.0 1.25 1.5]

// Image and post
#define GRADE_EXPOSURE 1.0 //[0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.25 1.5 1.75 2.0]
#define BLOOM_INTENSITY 0.25 //[0.0 0.25 0.5 0.75 1.0]
#define AO_QUALITY 0 //[0 1 2]
#define AO_STRENGTH 1.0 //[0.5 0.75 1.0 1.25]
#define TEXTURE_SOFTNESS 0.45 //[0.0 0.15 0.3 0.45 0.6]
#define GRADE_SATURATION 1.1 //[0.6 0.8 0.9 1.0 1.1 1.2 1.4]
#define GRADE_SRGB 0 //[0 1]

// Shadows
#define SHADOW_QUALITY 1536 //[1024 1536 2048]
#define SHADOW_DISTANCE 128 //[64 96 128 160 192]
#define SHADOW_FADE_START 80 //[50 55 60 65 70 75 80]
#define SHADOW_SOFTNESS 0 //[0 1 2]
#define CONTACT_SHADOWS 1 //[0 1]
#define FAR_SHADE 2 //[0 1 2]
#define SHADOW_ENTITIES 0 //[0 1]
#define SHADOW_BLOCK_ENTITIES 0 //[0 1]

// Advanced
#define COMPAT_LABPBR 0 //[0 1]
#define COMPAT_SHADOW_MANUAL_COMPARE 0 //[0 1]
#define PROFILE_ID 2 //[0 1 2 3 4]
#define LITEMATICA_FIX 1 //[0 1]

// Sky and night
#define NIGHT_BRIGHTNESS 1.0 //[0.5 0.75 1.0 1.5 2.0]
#define SKY_STARS 1 //[0 1]
#define SUN_AND_MOON_SIZE 1.0 //[0.5 0.75 1.0 1.5 2.0]
#define MOON_SHADING 1 //[0 1]
#define CLOUD_NIGHT_CORE 0 //[0 1 2]
#define CLOUD_EVOLUTION 1 //[0 1 2]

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
#define END_AIR 1 //[0 1 2 3]
#define DIMVOL_SMOOTH 1 //[0 1 2]

// Post: anti-aliasing, exposure and grade
#define EDGE_SMOOTHING 0 //[0 1 2]
#define EXPOSURE_MODE 0 //[0 1]
#define GRADE_VIBRANCE 1.1 //[1.0 1.05 1.1 1.2]

// Colored block light (Overworld only; see docs/COLORED_LIGHT.md)
#define COLORED_LIGHT_ENABLE 1 //[0 1]
#define COLORED_LIGHT_SATURATION 1.0 //[0.5 0.7 0.85 1.0 1.2]
#define COLORED_LIGHT_RANGE 15 //[8 10 12 15]
#define COLORED_LIGHT_DISTANCE 48 //[32 48 64]
#define COLORED_LIGHT_QUALITY 0 //[0 1]
#define LIGHT_SHADOWS 0 //[0 1]
#define COLORED_LIGHT_REDSTONE_WIRE 1 //[0 1]

// Volumetric light (Overworld only)
#define VL_QUALITY 1 //[0 1 2]
#define VL_DENSITY 1.0 //[0.5 1.0 1.5 2.0]
#define VL_TWILIGHT 0 //[0 1 2]
// END generated options

// Fixed values, not options: without a value list the menu and the options file do not change them.
#define HAZE_KEEP_COLOR 1.0
#define CLOUD_SUN_TINT 0.6
#define CLOUD_SUN_STRENGTH 0.8
#define SUNSET_WARMTH 1.0
#define GRADE_TOE 0.35
#define GRADE_DESAT 0.6
#define EYES_GLOW_GAIN 1.50
#define TAA_BLEND 0.15
#define TAA_SHARPEN 0.15
#define EXPOSURE_ADAPT_TIME 0.8
#define GRADE_COMPRESS 0.6

// Dev switches, not options. shaders.properties repeats both lines: Iris preprocesses it with the options only. 1 bakes
// the cloud weather map into images (sky/clouds/bake.glsl). The texel width is 4 or 8 blocks.
#define CLOUD_WEATHER_BAKE 0
#define CLOUD_WEATHER_TEXEL 8
// Dev switches, 0 is off. They are not menu options.
// Sky map pass: 1 marches the clouds cheaper, 2 also leaves out the detail noise.
#define SKYMAP_DEV_CLOUDS 0
// 1: the sky map updates the directions behind the camera every 16 frames.
#define SKYMAP_DEV_BACK 0
// 1: with no water on screen the sky map only gets a slow refresh.
#define SKYMAP_DEV_IDLE 0
// 1: a cheaper cloud march while the eye is under water.
#define CLOUD_DEV_UNDERWATER 0
// shaders.properties repeats the next two lines.
// 1: the cloud history is reprojected through a per pixel cloud distance (colortex14) and the cloud wind.
#define CLOUD_DEV_REPROJECT 0
// 1: deferred1_a.csh marches 1 cloud texel of 4 per frame and deferred1 reconstructs the buffer. Includes the
// reprojection of CLOUD_DEV_REPROJECT.
#define CLOUD_DEV_AMORTIZE 0

// Derived switches. Defines inside a conditional are not options. Shaders read TAA_ENABLED, AA_FXAA and CLOUD_DENOISE.
#if EDGE_SMOOTHING == 2
#define TAA_ENABLED 1
#define AA_FXAA 0
#elif EDGE_SMOOTHING == 1
#define TAA_ENABLED 0
#define AA_FXAA 1
#else
#define TAA_ENABLED 0
#define AA_FXAA 0
#endif
#if CLOUD_QUALITY > 0
#define CLOUD_DENOISE 1
#else
#define CLOUD_DENOISE 0
#endif

// Derived underwater switches. Every underwater path reads these and never the raw options, so Calm cannot be bypassed.
// The GLSL preprocessor has no ?: operator. With Normal comfort each macro expands to the plain option, so the code is
// the same as without the comfort option.
#define UW_CLEAR (UNDERWATER_WINDOW == 6)
#define UW_COMBINED (UNDERWATER_WINDOW == 7)
#define UW_CALM (UNDERWATER_COMFORT == 1)
#if UNDERWATER_COMFORT == 1
#define UW_DISTORT_EFF 0
#define UW_WETLENS_EFF 0
#define UW_RIPPLE_EFF (UNDERWATER_RIPPLE * 0.5)
#define UW_CAUSTIC_GAIN_EFF min(UNDERWATER_CAUSTIC_GAIN, 0.5)
#define UW_CAUSTIC_TS 0.5
#define UW_ADAPT_TIME (EXPOSURE_ADAPT_TIME * (isEyeInWater == 1 ? 2.0 : 1.0))
#else
#define UW_DISTORT_EFF UNDERWATER_DISTORT
#define UW_WETLENS_EFF UNDERWATER_WETLENS
#define UW_RIPPLE_EFF UNDERWATER_RIPPLE
#define UW_CAUSTIC_GAIN_EFF UNDERWATER_CAUSTIC_GAIN
#define UW_CAUSTIC_TS 1.0
#define UW_ADAPT_TIME EXPOSURE_ADAPT_TIME
#endif

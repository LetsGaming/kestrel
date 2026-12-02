// The only place where a pack option is defined. The settings block of shaders/settings.glsl and the profiles,
// screens and sliders of shaders/shaders.properties are generated from this file.
//
// To add an option: add it to a group, put it on a screen in SCREENS (or set hidden), run
// node tools/gen_options.mjs --write, then add the lines that node tools/gen_options.mjs --skeleton prints to
// shaders/lang/en_us.lang, then use it in the shader code.
//
// An option: { name, def, values }, all strings so that '1.50' and '0.0' keep their spelling.
//   profiles       the value of each profile that differs from def
//   slider         true: the menu shows a slider
//   hidden         true: on no screen, on purpose (internal markers, fine tuning, preset switches); the options file still sets it
//   accessibility  true: no profile sets it, so a profile switch keeps the player's value
//   partialLabels  true: only some values have a name in the language file
//   comment        a comment line above the define
// The order here is the order in settings.glsl and in the profile lines.

export const PROFILES = ['LOW', 'LEAN', 'BALANCED', 'HIGH', 'ULTRA'];
// The profile that equals the defaults.
export const DEFAULT_PROFILE = 'BALANCED';

export const GROUPS = [
  { comment: 'Lighting', options: [
    { name: 'LIGHT_SUN_INTENSITY', def: '1.5', values: '0.5 0.75 1.0 1.25 1.5 2.0', slider: true },
    { name: 'LIGHT_AMBIENT_INTENSITY', def: '1.0', values: '0.5 0.75 1.0 1.25 1.5 2.0', slider: true },
    { name: 'LIGHT_BLOCK_INTENSITY', def: '1.0', values: '0.5 0.75 1.0 1.25 1.5 2.0', slider: true },
    { name: 'HELD_LIGHT', def: '1', values: '0 1' },
    { name: 'FOLIAGE_SSS', def: '1', values: '0 1' },
    { name: 'EMITTER_GLOW', def: '1', values: '0 1 2' },
  ] },
  { comment: 'Sky and clouds', options: [
    { name: 'FOG_DENSITY', def: '1.0', values: '0.0 0.5 1.0 1.5 2.0 3.0 4.0 6.0', slider: true },
    { name: 'HAZE_START', def: '64', values: '0 32 48 56 64 80 96 128 256', hidden: true,
      profiles: { LOW: '48', LEAN: '56', HIGH: '80', ULTRA: '96' } },
    { name: 'HORIZON_FOG', def: '0.75', values: '0.0 0.25 0.5 0.75 1.0 1.5 2.0', slider: true },
    { name: 'LOD_RANGE_HINT', def: '2048', values: '0 512 1024 1536 2048 3072 4096' },
    { name: 'CLOUDS_HEIGHT', def: '0', values: '0 96 112 128 144 160 176 192 208 224 240 256 288 320 352 384 416 448 480 512', slider: true, partialLabels: true },
    { name: 'CLOUDS_LIFT_TALL', def: '0', values: '0 1', hidden: true },
    { name: 'CLOUD_SHADOWS', def: '1', values: '0 1 2',
      profiles: { LOW: '0', LEAN: '0', HIGH: '2', ULTRA: '2' } },
    { name: 'CLOUD_SHADOW_STRENGTH', def: '0.3', values: '0.3 0.45 0.6 0.75 0.9', hidden: true },
    { name: 'CLOUDS_AMOUNT', def: '2', values: '0 1 2 3' },
    { name: 'CLOUD_QUALITY', def: '1', values: '0 1 2 3',
      profiles: { LOW: '0', LEAN: '0', HIGH: '2', ULTRA: '3' } },
  ] },
  { comment: 'Water', options: [
    { name: 'WATER_QUALITY', def: '1', values: '0 1',
      profiles: { LOW: '0' } },
    { name: 'WATER_WAVE_STRENGTH', def: '1.0', values: '0.5 1.0 1.5', slider: true },
    { name: 'WATER_WAVE_SPEED', def: '0.7', values: '0.5 0.7 1.0 1.5' },
    { name: 'WATER_CLARITY', def: '1.0', values: '0.5 1.0 1.5 2.0', slider: true },
    { name: 'WATER_REFRACTION', def: '1.0', values: '0.0 0.5 1.0 1.5', slider: true,
      profiles: { LOW: '0.0' } },
    { name: 'REFLECTIONS', def: '1', values: '0 1 2',
      profiles: { LOW: '0', LEAN: '0', HIGH: '2', ULTRA: '2' } },
    { name: 'WATER_SAT_NEAR', def: '0.15', values: '0.0 0.15 0.3', hidden: true },
    { name: 'UNDERWATER_DISTORT', def: '0', values: '0 1' },
    { name: 'UNDERWATER_WINDOW', def: '7', values: '6 7',
      profiles: { LOW: '6', LEAN: '6' } },
    { name: 'UNDERWATER_SURFACE', def: '1', values: '0 1 2' },
    { name: 'UNDERWATER_COMFORT', def: '0', values: '0 1', accessibility: true },
    { name: 'UNDERWATER_SURFACE_MOTION', def: '1', values: '0 1 2', accessibility: true },
    { name: 'UNDERWATER_RIPPLE', def: '1.0', values: '0.0 0.5 1.0 1.5', hidden: true },
    { name: 'UNDERWATER_MIRROR', def: '1', values: '0 1', hidden: true,
      profiles: { LOW: '0' } },
    { name: 'UNDERWATER_CAUSTICS', def: '1', values: '0 1' },
    { name: 'UNDERWATER_VIS', def: '2', values: '0 1 2', hidden: true },
    { name: 'UNDERWATER_CAUSTIC_GAIN', def: '0.5', values: '0.5 1.0 1.5', hidden: true },
    { name: 'UNDERWATER_WETLENS', def: '0', values: '0 1' },
    { name: 'WATER_FOAM', def: '1', values: '0 1',
      profiles: { LOW: '0', LEAN: '0' } },
    { name: 'WATER_FAR_TEXTURE', def: '1', values: '0 1', hidden: true,
      profiles: { LOW: '0' } },
    { name: 'GLASS_REFLECTIONS', def: '0', values: '0 1', hidden: true },
  ] },
  { comment: 'Weather', options: [
    { name: 'WETNESS_QUALITY', def: '1', values: '0 1 2',
      profiles: { LOW: '0', HIGH: '2', ULTRA: '2' } },
    { name: 'PUDDLE_AMOUNT', def: '1.0', values: '0.5 1.0 1.5', slider: true },
    { name: 'RAIN_STYLE', def: '1', values: '0 1', hidden: true },
    { name: 'RAIN_SKY_TINT', def: '1', values: '0 1 2' },
    { name: 'LIGHTNING_FLASH', def: '0', values: '0 1 2' },
    { name: 'DRIFT_SAND_SNOW', def: '1', values: '0 1 2',
      profiles: { LOW: '0', LEAN: '0' } },
    { name: 'FOLIAGE_WAVING', def: '1', values: '0 1 2',
      profiles: { LOW: '0', LEAN: '0' } },
    { name: 'FOLIAGE_WAVE_SPEED', def: '0.75', values: '0.5 0.75 1.0 1.25 1.5' },
  ] },
  { comment: 'Image and post', options: [
    { name: 'GRADE_EXPOSURE', def: '1.0', values: '0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.25 1.5 1.75 2.0', slider: true },
    { name: 'BLOOM_INTENSITY', def: '0.25', values: '0.0 0.25 0.5 0.75 1.0', slider: true,
      profiles: { LOW: '0.0', LEAN: '0.0', HIGH: '0.5', ULTRA: '0.5' } },
    { name: 'AO_QUALITY', def: '0', values: '0 1 2',
      profiles: { HIGH: '2', ULTRA: '2' } },
    { name: 'AO_STRENGTH', def: '1.0', values: '0.5 0.75 1.0 1.25', slider: true, hidden: true },
    { name: 'TEXTURE_SOFTNESS', def: '0.45', values: '0.0 0.15 0.3 0.45 0.6', slider: true },
    { name: 'GRADE_SATURATION', def: '1.1', values: '0.6 0.8 0.9 1.0 1.1 1.2 1.4', slider: true },
    { name: 'GRADE_SRGB', def: '0', values: '0 1', hidden: true },
  ] },
  { comment: 'Shadows', options: [
    { name: 'SHADOW_QUALITY', def: '1536', values: '1024 1536 2048',
      profiles: { LOW: '1024', LEAN: '1024', HIGH: '2048', ULTRA: '2048' } },
    { name: 'SHADOW_DISTANCE', def: '128', values: '64 96 128 160 192',
      profiles: { LOW: '64', LEAN: '96', HIGH: '192', ULTRA: '192' } },
    { name: 'SHADOW_FADE_START', def: '80', values: '50 55 60 65 70 75 80', hidden: true,
      profiles: { LOW: '65', LEAN: '65' } },
    { name: 'SHADOW_SOFTNESS', def: '0', values: '0 1 2' },
    { name: 'CONTACT_SHADOWS', def: '1', values: '0 1',
      profiles: { LOW: '0', LEAN: '0' } },
    { name: 'FAR_SHADE', def: '2', values: '0 1 2',
      profiles: { LOW: '0', LEAN: '1' } },
    { name: 'SHADOW_ENTITIES', def: '0', values: '0 1' },
    { name: 'SHADOW_BLOCK_ENTITIES', def: '0', values: '0 1' },
  ] },
  { comment: 'Advanced', options: [
    { name: 'COMPAT_LABPBR', def: '0', values: '0 1',
      profiles: { HIGH: '1', ULTRA: '1' } },
    { name: 'COMPAT_SHADOW_MANUAL_COMPARE', def: '0', values: '0 1' },
    // The value of each profile is its index in PROFILES.
    { name: 'PROFILE_ID', def: String(PROFILES.indexOf(DEFAULT_PROFILE)), values: PROFILES.map((_, i) => i).join(' '), hidden: true,
      profiles: Object.fromEntries(PROFILES.map((p, i) => [p, String(i)])) },
    { name: 'LITEMATICA_FIX', def: '1', values: '0 1' },
  ] },
  { comment: 'Sky and night', options: [
    { name: 'NIGHT_BRIGHTNESS', def: '1.0', values: '0.5 0.75 1.0 1.5 2.0' },
    { name: 'SKY_STARS', def: '1', values: '0 1' },
    { name: 'SUN_AND_MOON_SIZE', def: '1.0', values: '0.5 0.75 1.0 1.5 2.0', slider: true },
    { name: 'MOON_SHADING', def: '1', values: '0 1', hidden: true },
    { name: 'CLOUD_NIGHT_CORE', def: '0', values: '0 1 2' },
    { name: 'CLOUD_EVOLUTION', def: '1', values: '0 1 2',
      profiles: { LOW: '0', LEAN: '0' } },
  ] },
  { comment: 'Nether and End. NETHER_ATMOSPHERE: 0 flat vanilla-like fog, 1 analytic layers, 2 plus bloom haze (recommended), 3 plus the march with history (optional, in no profile).', options: [
    { name: 'NETHER_ATMOSPHERE', def: '2', values: '0 1 2 3',
      profiles: { LOW: '1', LEAN: '1' } },
    { name: 'NETHER_EMBERS', def: '0', values: '0 1',
      profiles: { HIGH: '1', ULTRA: '1' } },
    { name: 'NETHER_SHIMMER', def: '0', values: '0 1' },
    { name: 'NETHER_INTENSITY', def: '1.0', values: '0.5 1.0 1.5', hidden: true,
      comment: 'Strength of every visible Nether atmosphere term (lava glow in the air, ash body, low haze, bloom haze, volume light). 1.0 is the tuned look.' },
    { name: 'END_SKY', def: '1', values: '0 1', hidden: true },
    { name: 'END_STARS', def: '2', values: '0 1 2', hidden: true },
    { name: 'END_KEY_LIGHT', def: '2', values: '0 1 2', hidden: true },
    { name: 'END_HERO_GLOW', def: '1', values: '0 1', hidden: true },
    { name: 'END_FOG', def: '1', values: '0 1 2' },
    { name: 'END_AIR', def: '1', values: '0 1 2 3',
      profiles: { LOW: '0', LEAN: '0', HIGH: '2', ULTRA: '3' } },
    { name: 'DIMVOL_SMOOTH', def: '1', values: '0 1 2', hidden: true,
      profiles: { LOW: '0', LEAN: '0' } },
  ] },
  { comment: 'Post: anti-aliasing, exposure and grade', options: [
    { name: 'EDGE_SMOOTHING', def: '0', values: '0 1 2' },
    { name: 'EXPOSURE_MODE', def: '0', values: '0 1' },
    { name: 'GRADE_VIBRANCE', def: '1.1', values: '1.0 1.05 1.1 1.2', slider: true, hidden: true },
  ] },
  { comment: 'Colored block light (Overworld only; see docs/COLORED_LIGHT.md)', options: [
    { name: 'COLORED_LIGHT_ENABLE', def: '1', values: '0 1',
      profiles: { LOW: '0', LEAN: '0' } },
    { name: 'COLORED_LIGHT_SATURATION', def: '1.0', values: '0.5 0.7 0.85 1.0 1.2', slider: true },
    { name: 'COLORED_LIGHT_RANGE', def: '15', values: '8 10 12 15', hidden: true },
    { name: 'COLORED_LIGHT_DISTANCE', def: '48', values: '32 48 64',
      profiles: { HIGH: '64', ULTRA: '64' } },
    { name: 'COLORED_LIGHT_QUALITY', def: '0', values: '0 1', hidden: true,
      profiles: { HIGH: '1', ULTRA: '1' } },
    { name: 'LIGHT_SHADOWS', def: '0', values: '0 1', hidden: true,
      profiles: { HIGH: '1', ULTRA: '1' } },
    { name: 'COLORED_LIGHT_REDSTONE_WIRE', def: '1', values: '0 1' },
  ] },
  { comment: 'Volumetric light (Overworld only)', options: [
    { name: 'VL_QUALITY', def: '1', values: '0 1 2',
      profiles: { LOW: '0', LEAN: '0', HIGH: '2', ULTRA: '2' } },
    { name: 'VL_DENSITY', def: '1.0', values: '0.5 1.0 1.5 2.0', slider: true },
    { name: 'VL_TWILIGHT', def: '0', values: '0 1 2', hidden: true },
  ] },
];

// The menu. name '' is the main screen. Each string is a row or a part of the screen; the tokens are option names,
// [SCREEN] for a sub page, <profile> and <empty>.
export const SCREENS = [
  { name: '', columns: 2, items: [
    '<profile> <empty>',
    'GRADE_EXPOSURE SHADOW_QUALITY',
    'REFLECTIONS VL_QUALITY',
    '[COLORED_LIGHT] BLOOM_INTENSITY',
    '<empty> <empty>',
    '[SKY] [WATER]',
    '[LIGHTING] [SHADOWS]',
    '[WEATHER] [DIMENSIONS]',
    '[PICTURE] [COMFORT]',
    '[ADVANCED] <empty>',
  ] },
  { name: 'SKY', columns: 2, items: [
    'CLOUDS_AMOUNT CLOUD_QUALITY',
    'CLOUDS_HEIGHT CLOUD_EVOLUTION',
    'CLOUD_SHADOWS CLOUD_NIGHT_CORE',
    'FOG_DENSITY HORIZON_FOG',
    'SUN_AND_MOON_SIZE SKY_STARS',
    'NIGHT_BRIGHTNESS <empty>',
  ] },
  { name: 'WATER', columns: 2, items: [
    'WATER_QUALITY REFLECTIONS',
    'WATER_WAVE_STRENGTH WATER_WAVE_SPEED',
    'WATER_CLARITY WATER_REFRACTION',
    'WATER_FOAM [WATER_UNDER]',
  ] },
  { name: 'WATER_UNDER', columns: 2, items: [
    'UNDERWATER_COMFORT UNDERWATER_SURFACE_MOTION',
    'UNDERWATER_WINDOW UNDERWATER_SURFACE',
    'UNDERWATER_CAUSTICS <empty>',
  ] },
  { name: 'LIGHTING', columns: 2, items: [
    'LIGHT_SUN_INTENSITY LIGHT_AMBIENT_INTENSITY',
    'LIGHT_BLOCK_INTENSITY HELD_LIGHT',
    'EMITTER_GLOW FOLIAGE_SSS',
    '[COLORED_LIGHT] <empty>',
    'VL_QUALITY VL_DENSITY',
  ] },
  { name: 'COLORED_LIGHT', columns: 2, items: [
    'COLORED_LIGHT_ENABLE COLORED_LIGHT_SATURATION',
    'COLORED_LIGHT_DISTANCE COLORED_LIGHT_REDSTONE_WIRE',
  ] },
  { name: 'SHADOWS', columns: 2, items: [
    'SHADOW_QUALITY SHADOW_DISTANCE',
    'SHADOW_SOFTNESS CONTACT_SHADOWS',
    'FAR_SHADE <empty>',
    'SHADOW_ENTITIES SHADOW_BLOCK_ENTITIES',
  ] },
  { name: 'WEATHER', columns: 2, items: [
    'WETNESS_QUALITY PUDDLE_AMOUNT',
    'RAIN_SKY_TINT DRIFT_SAND_SNOW',
    'FOLIAGE_WAVING FOLIAGE_WAVE_SPEED',
  ] },
  { name: 'DIMENSIONS', columns: 2, items: [
    'NETHER_ATMOSPHERE NETHER_EMBERS',
    'END_FOG END_AIR',
  ] },
  { name: 'PICTURE', columns: 2, items: [
    'GRADE_SATURATION BLOOM_INTENSITY',
    'AO_QUALITY TEXTURE_SOFTNESS',
    'EDGE_SMOOTHING EXPOSURE_MODE',
  ] },
  { name: 'COMFORT', columns: 2, items: [
    'UNDERWATER_COMFORT <empty>',
    'LIGHTNING_FLASH NETHER_SHIMMER',
    'UNDERWATER_DISTORT UNDERWATER_WETLENS',
  ] },
  { name: 'ADVANCED', columns: 2, items: [
    'COMPAT_LABPBR LITEMATICA_FIX',
    'COMPAT_SHADOW_MANUAL_COMPARE <empty>',
    'LOD_RANGE_HINT <empty>',
  ] },
];

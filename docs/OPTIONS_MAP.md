# KESTREL options map

This file lists the menu pages of the pack and the contents of each page. Open the shader settings in game and follow the list. Each tip in game ends with the cost: none, low, medium or high.

## Main page

| Entry | What it does |
|---|---|
| Preset | Low-end PC, Fast, Balanced (recommended), Quality, Ultra. |
| Overall Brightness | Makes the picture brighter or darker. |
| Shadow Detail | Sets how sharp shadows are. |
| Water Reflections | Shows trees and buildings in the water. |
| Light Shafts | Shows beams of sunlight through trees. |
| Colored Light Options | A page with the colored glow from soul torches, lava and glowstone. |
| Glow | A soft glow around the sun and lamps. |

Below these, the main page links to the pages.

## Pages

| Page | What is on it |
|---|---|
| Sky and Clouds | Cloud amount, quality, height, changing clouds, cloud shadows, night cloud density, distance haze, horizon haze, sun and moon size, stars, night light. |
| Water | Water detail, reflections, wave strength, wave speed, murkiness, bending, shore foam. Page Underwater: calm underwater, surface motion, sky from below, surface visibility, dancing sunlight. |
| Lighting | Sun, sky, torch and lamp light, held torch light, light block glow, glowing leaves, light shafts and their strength. Link to Colored Light Options. |
| Colored Light Options | Colored lights switch, color strength, distance, redstone wire glow. |
| Shadows | Detail, distance, softness, contact shadows, far land shading, mob shadows, chest and sign shadows. |
| Weather and Plants | Wet ground, puddle amount, rainy sky color, drifting snow and sand, plants swaying, sway speed. |
| Nether and End | Nether air, Nether embers, End void fog, End glowing fog. |
| Picture | Color strength, glow, corner shading, texture softness, smooth edges (Off, Fast, Smooth), eye adaptation. |
| Comfort | Calm underwater (first on this page and first on the Underwater page), lightning flash, heat shimmer, underwater wobble, wet lens after diving. |
| Mods and Packs | Resource pack bumps and shine, Litematica support, far terrain mod range. |

Shadow Detail, Water Reflections, Light Shafts and Glow are on the main page and also on their own page.

## Hidden options

Hidden options have no button. They work from the options file. `hidden: true` in `tools/options.mjs` marks them. `tools/check_options.mjs` reports every option that is on no screen and not marked hidden. A preset sets them too.

| Group | Options |
|---|---|
| Internal markers and workarounds | `PROFILE_ID`, `COMPAT_SHADOW_MANUAL_COMPARE` (a compatibility switch for GPUs where shadows look fully lit or fully dark) |
| Set by the preset | `HAZE_START`, `COLORED_LIGHT_QUALITY`, `LIGHT_SHADOWS` (an unfinished test feature, on in Quality and Ultra), `SHADOW_FADE_START`, `DIMVOL_SMOOTH`, `WATER_FAR_TEXTURE`, `UNDERWATER_MIRROR` |
| Sky, clouds and weather | `CLOUD_SHADOW_STRENGTH`, `CLOUDS_LIFT_TALL`, `MOON_SHADING`, `RAIN_STYLE` |
| Water and under water | `WATER_SAT_NEAR`, `GLASS_REFLECTIONS` (experimental), `UNDERWATER_RIPPLE`, `UNDERWATER_VIS`, `UNDERWATER_CAUSTIC_GAIN` |
| Light and picture | `COLORED_LIGHT_RANGE`, `AO_STRENGTH`, `VL_TWILIGHT`, `GRADE_VIBRANCE`, `GRADE_SRGB` (screen troubleshooting) |
| Nether and End | `NETHER_INTENSITY`, `END_SKY`, `END_STARS`, `END_KEY_LIGHT`, `END_HERO_GLOW` |

## Fixed values

These are not options. `shaders/settings.glsl` defines them without a value list: `HAZE_KEEP_COLOR`, `CLOUD_SUN_TINT`, `CLOUD_SUN_STRENGTH`, `SUNSET_WARMTH`, `GRADE_TOE`, `GRADE_DESAT`, `GRADE_COMPRESS`, `EYES_GLOW_GAIN`, `EXPOSURE_ADAPT_TIME`, `TAA_BLEND`, `TAA_SHARPEN`.

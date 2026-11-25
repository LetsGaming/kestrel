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
| Colored Light Options | A page with the switch for the colored glow from soul torches, lava and glowstone. It also has the strength, the spread and the distance of the glow. |
| Glow | A soft glow around the sun and lamps. |

## Pages

| Page | What is on it |
|---|---|
| Sky and Clouds | Sun and moon size, night light, stars, moon shading, distance haze, haze start, horizon haze, far terrain mod range. Page Clouds: amount, quality, height, raise clouds up high, changing clouds, cloud shadows, shadow range and darkness, night cloud density. |
| Water | Water detail, wave strength, murkiness, bending, soften near water, shore foam, far water waves, wave speed, reflections, glass reflections. Page Underwater: calm underwater, surface motion, sky from below, surface visibility, surface ripples, surface from below, surface mirror detail, underwater range, dancing sunlight, sunlight strength. |
| Lighting | Sun, sky and torch brightness, held torch light, glowing leaves, light block glow, light shafts (quality, strength, dawn and dusk boost). Page Shadows: detail, distance, distant shading, contact shadows, softness, mob shadows, chest and sign shadows. Page Colored Light Options: switch, strength, spread, distance. |
| Weather and Plants | Wet weather, puddle amount, rain style, rainy sky color, plants swaying and sway speed. |
| Picture Effects | Corner shading and its power, texture softness, glow quality, eye adaptation (how brightness follows the scene), smooth jagged edges (Off, Fast, Smooth). Page Colors: color strength, boost dull colors, screen color fix. |
| Nether and End | Nether air, embers and strength. End sky glow, stars, lighting style, island glow, void fog and glowing fog. |
| Comfort Options | Calm underwater (first on this page and first on the Underwater page), lightning flash, heat shimmer, plants swaying, sway speed, wave speed, underwater wobble, wet lens after diving. |
| Pack and Mod Support | Resource pack bumps and shine, Litematica support. |

## Hidden options

Hidden options have no button. They work from the options file. `HIDDEN_OPTIONS` in `tools/check_options.mjs` lists them. The tool reports every option that is on no screen and not on the list.

| Group | Options |
|---|---|
| Debug and internal markers (not for players) | `DEBUG_VIEW`, `HAND_DEBUG`, `LODW_PROBE`, `PROFILE_ID`, `COMPAT_SHADOW_MANUAL_COMPARE` (a compatibility switch for GPUs where shadows look fully lit or fully dark), `LIGHT_SHADOWS` (the Darker Room Corners test feature, on in the Quality preset) |
| Set by the preset, one value is right | `CLOUD_SHADOW_MAP`, `COLORED_LIGHT_QUALITY`, `SHADOW_FADE_START`, `SHADOW_DISTORT_K`, `HAZE_KEEP_COLOR`, `DIMVOL_SMOOTH` |
| Look tuners with a tested default | `CLOUD_SUN_TINT`, `CLOUD_SUN_STRENGTH`, `SUNSET_WARMTH`, `EYES_GLOW_GAIN`, `GRADE_TOE`, `GRADE_DESAT`, `GRADE_CURVE`, `GRADE_COMPRESS`, `EXPOSURE_ADAPT_TIME` |
| Fixes that are on by default (a switch only to compare) | `UNDERWATER_CONSISTENT`, `UNDERWATER_DEPTH_TINT`, `UNDERWATER_MAP_SMOOTH`, `UNDERWATER_WINDOW_FILTER`, `UNDERWATER_FOG_MODEL`, `WATER_GLINT_STABLE`, `WATER_HANDOVER_SOFT`, `PUDDLE_LOOK`, `RAIN_RING_SOFT` |
| Only matters with a mode that is off in every preset | `TAA_BLEND`, `TAA_SHARPEN` (TAA needs `EDGE_SMOOTHING` 2) |

`TAA_BLEND`, `TAA_SHARPEN` and `EXPOSURE_ADAPT_TIME` have tooltips and preset values, but no button. If you turn on TAA or eye adaptation, you cannot change these options in the menu.

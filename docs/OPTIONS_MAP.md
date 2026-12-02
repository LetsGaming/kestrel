# Solane options map

This file lists the menu pages of the pack and the contents of each page. Open the shader settings in game and follow the list. Each tip in game ends with the cost: none, low, medium or high.

> **Needs maintenance.** The two tables below copy the menu. Update them when `SCREENS` in [tools/options.mjs](../tools/options.mjs) changes. `SCREENS` is correct if they differ.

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
| Mods and Packs | Resource pack bumps and shine, Litematica support, a shadow compatibility switch, far terrain mod range. |

Shadow Detail, Water Reflections, Light Shafts and Glow are on the main page and also on their own page.

## Hidden options

Hidden options have no button. They work from the options file, and a preset sets them too. [tools/options.mjs](../tools/options.mjs) lists every option with its values and preset values. `hidden: true` marks the hidden ones. `tools/check_options.mjs` reports every option that is on no screen and not marked hidden.

The in-game names and tooltips are in [shaders/lang/en_us.lang](../shaders/lang/en_us.lang).

## Fixed values

Some look values are not options. The block "Fixed values, not options" in [shaders/settings.glsl](../shaders/settings.glsl) defines them without a value list, so the menu and the options file do not change them.

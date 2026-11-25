# KESTREL

KESTREL is a shader pack for Minecraft, built for Iris. It draws a physically based sky, volumetric clouds, living water and colored block light, and it carries the same look to far terrain rendered by Voxy.

The pack ships five presets, from Low-end PC to Ultra, and a settings menu that starts with six simple controls. Every option has a plain tooltip that ends with what it costs: none, low, medium or high.

## Screenshots

![Sunset over open sea](docs/images/sea-sunset.jpg)
*Sunset over open sea: the sun glitter, the sky and the clouds are reflected in the waves.*

![A bay at sunset](docs/images/bay-sunset.jpg)
*A bay at sunset: warm clouds, long shadows from the grass and a village in the light.*

![Clouds over a bay](docs/images/bay-clouds.jpg)
*Volumetric clouds with flat bases and grey undersides, over far terrain shown by Voxy.*

![A cherry grove](docs/images/cherry-grove.jpg)
*A cherry grove at noon.*

![Under water](docs/images/underwater.jpg)
*Under water: the sky and the clouds seen through the surface (Combined view).*

![A thunderstorm](docs/images/thunderstorm.jpg)
*A thunderstorm at dusk: a dark cloud deck and slanted rain.*

All pictures use the Ultra preset at 2560x1440 with vanilla textures and a hidden interface.

## Features

- **Sky.** A clear blue gradient, a warm sunset glow, a sun disc, a moon that follows the moon phase, stars and a faint Milky Way. Twilight changes smoothly, and nights stay readable.
- **Clouds.** Round cumulus masses with flat bases, bright tops and grey undersides, a thin patchy layer and high fibres above. Rain brings a dark storm deck. Night clouds take the light of the moon. Clouds can slowly grow, thin out and fade over minutes (Changing Clouds).
- **Cloud shadows.** Clouds shade the ground and the light shafts. The shadows follow the clouds and reach about 1500 blocks, so far land gets them too.
- **Sun and moon shadows.** Soft shadows that widen with distance and fade out without a hard edge. Ambient occlusion adds contact shading in creases and under leaves.
- **Colored block light.** Soul torches, lava, glowstone, sea lanterns, froglights and amethyst tint nearby surfaces with their own color. Solid walls block the light. Held light sources light their surroundings. High and Ultra add block light shadows.
- **Water.** Animated waves, reflections of the sky and clouds, a sun glint, depth colors, refraction, and glass that tints what is behind it. Far water shown by Voxy matches the water near you.
- **Under water.** You see the whole sky and the clouds through the surface. The Combined view adds a calm wave surface and a soft Snell window. Surface Visibility sets how strong it is, and Surface Motion sets how fast the surface moves. Dancing sunlight moves over the lake bed.
- **Weather.** Rain and snow fall at a slant and are lit by the sky. Wet ground darkens, covered places stay dry, and flat ground gets puddles that mirror the sky. Thunderstorms can flash the sky (Lightning Flash, off by default).
- **Plants and light.** Leaves, grass, flowers, crops, vines and kelp sway in the wind, and their shadows move with them. Leaves glow with the sun behind them.
- **Nether and End.** The Nether has layered fog with lava glow and an ash option. The End has a sky with horizon glow, violet light that points at the main island, and glowing fog in the void.
- **Image.** Bloom, adaptive exposure that follows the scene slowly, a film-like tonemap, and optional temporal anti-aliasing or a cheap edge smoothing.
- **Resource packs.** Optional labPBR materials (normal maps, shine, metal and emissive pixels). Litematica ghost blocks and overlays render correctly.
- **Comfort.** A Comfort Options page collects the effects that can bother some players: Calm Underwater, Surface Motion, Lightning Flash, Plants Swaying and Heat Shimmer.

## Requirements

| Part | Version |
|---|---|
| Minecraft | 26.3 |
| Mod loader | Fabric |
| Iris | 1.11.7 or newer |
| Sodium | required by Iris |
| Voxy | optional, for far terrain |
| GPU | OpenGL 4.3 with compute shaders (the pack uses the Iris features `CUSTOM_IMAGES` and `COMPUTE_SHADERS`) |

KESTREL is tested on an AMD RX 9060 XT with Iris 1.11.7 on Windows 11. Intel and NVIDIA GPUs are not tested yet. If the pack fails to load on yours, please report the GPU, the driver version and the first error line of `latest.log`.

## Installation

1. Install Fabric, Sodium and Iris for Minecraft 26.3.
2. Download the KESTREL zip. Put the zip, or a folder named `KESTREL` that holds the `shaders` folder, into `.minecraft/shaderpacks/`.
3. Start the game. Open Options, Video Settings, Shader Packs, and pick KESTREL.
4. Pick a preset on the first line of the shader settings. Balanced is the default.

## Presets

| Preset | For | What it does |
|---|---|---|
| Low-end PC | Old computers and laptops | The cheapest set. No light shafts, no ambient occlusion, no bloom, no colored light, flat water. |
| Fast | Computers that struggle with Balanced | Water, ambient occlusion and wet weather stay on. No light shafts, bloom or colored light. |
| Balanced (recommended) | Most computers | The full look at moderate cost: volumetric clouds, cloud shadows, light shafts, ambient occlusion, bloom and colored light. |
| Quality | Strong graphics cards | Sharper shadows, finer clouds, block light shadows, resource pack materials and sharper water. |
| Ultra | The longest view | Quality with the longest haze start and the finest clouds. |

A preset sets every option except Calm Underwater, which is an accessibility switch.

## Options

The first settings page holds the preset and six controls: Overall Brightness, Shadow Detail, Water Reflections, Light Shafts, Colored Light Options and Glow. Sky and Clouds, Water, Lighting, Weather and Plants, Picture Effects, Nether and End, Comfort Options and Pack and Mod Support are separate pages.

- [Player guide](docs/PLAYER_GUIDE.md): what to change for your computer and your taste.
- [Options map](docs/OPTIONS_MAP.md): one page that lists every settings page.

## Compatibility and known limits

- Far terrain from Voxy gets the same sky, clouds and water. Programs for Distant Horizons exist but are not tested in game.
- The cloud layer can look slightly different on Voxy pixels than on normal terrain.
- labPBR materials need a resource pack with labPBR textures. Without one, leave Resource Pack Materials off.
- The Litematica mode "Render Blocks As Translucent" cannot be fixed by a shader pack. Keep it off.
- Temporal anti-aliasing is off by default.

## Troubleshooting

- **The pack does not load.** Check that Iris is 1.11.7 or newer and that your driver supports OpenGL 4.3 compute shaders. Report the first error line of `latest.log`.
- **The game runs slowly.** Pick Fast or Low-end PC. Lower Cloud Quality and Shadow Detail first. The player guide has a section for slow games.
- **You feel dizzy under water.** Switch Calm Underwater to Calm, or set Surface Motion to Off.
- **Something looks wrong.** Turn Resource Pack Materials off if your resource pack has no labPBR textures. Reset all options with Shift and click on Reset in the shader settings.

When you report a problem, add the pack version, the preset, the GPU and driver, the Iris, Sodium and Voxy versions, and a screenshot.

## Documentation

- [Player guide](docs/PLAYER_GUIDE.md)
- [Options map](docs/OPTIONS_MAP.md)
- [Architecture](docs/ARCHITECTURE.md): how the render passes fit together.
- [Glossary](docs/GLOSSARY.md)
- [Changelog](CHANGELOG.md)

Contributors can build a release zip with `node tools/pack_release.mjs --version <version>` and run the checks in `tools/` (`check_glsl`, `check_options`, `check_voxy`, `check_pack_files`).

## License and credits

KESTREL is free for personal play. You may record, stream and post screenshots with it, and add the unmodified download to a modpack with credit. You may not re-upload it, sell it or build another pack from it without permission. The full terms are in [LICENSE](LICENSE). The pack runs on Iris, Sodium and Voxy, which keep their own licenses. The noise textures in `shaders/textures/` are generated by the pack's own tools.

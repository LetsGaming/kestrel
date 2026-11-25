# KESTREL

KESTREL is a shader pack for Minecraft. It runs on Iris. It draws a physically based sky, volumetric clouds, animated water and colored block light. It gives far terrain from Voxy the same look.

The pack has five presets, from Low-end PC to Ultra. The first settings page has six simple controls. Every option has a tooltip that ends with its cost: none, low, medium or high.

## Screenshots

![Sunset over open sea](docs/images/sea-sunset.jpg)
*Sunset over open sea. The waves reflect the sun glitter, the sky and the clouds.*

![A bay at sunset](docs/images/bay-sunset.jpg)
*A bay at sunset. The clouds are warm, the grass casts long shadows and the village is in the light.*

![Clouds over a bay](docs/images/bay-clouds.jpg)
*Volumetric clouds with flat bases and grey undersides, over far terrain from Voxy.*

![A cherry grove](docs/images/cherry-grove.jpg)
*A cherry grove at noon.*

![Under water](docs/images/underwater.jpg)
*Under water. The surface shows the sky and the clouds (Combined view).*

![A thunderstorm](docs/images/thunderstorm.jpg)
*A thunderstorm at dusk with a dark cloud deck and slanted rain.*

All pictures use the Ultra preset at 2560x1440, vanilla textures and a hidden interface.

## Features

- **Sky.** Blue gradient, sunset glow, sun disc, moon with phases, stars and a faint Milky Way. Twilight changes smoothly. Nights stay readable.
- **Clouds.** Round cumulus masses have flat bases, bright tops and grey undersides. A thin patchy layer and high fibres sit above them. Rain brings a dark storm deck. At night, the moon lights the clouds. With Changing Clouds, clouds grow, thin out and fade over minutes.
- **Cloud shadows.** Clouds shade the ground and the light shafts. The shadows follow the clouds and reach about 1500 blocks, so far land gets them too.
- **Sun and moon shadows.** Shadows get softer with distance and fade out without a hard edge. Ambient occlusion shades creases and the area under leaves.
- **Colored block light.** Soul torches, lava, glowstone, sea lanterns, froglights and amethyst tint nearby surfaces with their own color. Solid walls block the light. Held light sources light their surroundings. High and Ultra add block light shadows.
- **Water.** Waves move. The surface reflects the sky and the clouds. It also has a sun glint, depth colors and refraction. Glass tints what is behind it. Far water from Voxy matches the water near you.
- **Under water.** You see the whole sky and the clouds through the surface. The Combined view adds a calm wave surface and a soft Snell window. Surface Visibility sets how strong the surface looks. Surface Motion sets how fast it moves. Moving sunlight patches cover the lake bed.
- **Weather.** Rain and snow fall at a slant. The sky lights them. Wet ground gets darker, covered places stay dry and flat ground gets puddles that mirror the sky. Thunderstorms can flash the sky (Lightning Flash, off by default).
- **Plants and light.** Leaves, grass, flowers, crops, vines and kelp sway in the wind. Their shadows move with them. Leaves glow when the sun is behind them.
- **Nether and End.** The Nether has layered fog, lava glow and an ash option. The End has a sky with horizon glow, violet light that points at the main island and glowing fog in the void.
- **Image.** Bloom, adaptive exposure that follows the scene slowly, a film-like tonemap, and optional temporal anti-aliasing (TAA) or a cheap edge smoothing.
- **Resource packs.** Optional labPBR materials: normal maps, shine, metal and emissive pixels. Litematica ghost blocks and overlays render correctly.
- **Comfort.** The Comfort Options page collects the effects that can bother some players: Calm Underwater, Surface Motion, Lightning Flash, Plants Swaying and Heat Shimmer.

## Requirements

| Part | Version |
|---|---|
| Minecraft | 26.3 |
| Mod loader | Fabric |
| Iris | 1.11.7 or newer |
| Sodium | Required by Iris |
| Voxy | Optional, for far terrain |
| GPU | OpenGL 4.3 with compute shaders (the pack needs the Iris features `CUSTOM_IMAGES` and `COMPUTE_SHADERS`) |

The pack was tested on an AMD RX 9060 XT with Iris 1.11.7 on Windows 11. Intel and NVIDIA GPUs are not tested. If the pack does not load on your GPU, report the GPU, the driver version and the first error line of `latest.log`.

## Installation

1. Install Fabric, Sodium and Iris for Minecraft 26.3.
2. Download the KESTREL zip. Put the zip in `.minecraft/shaderpacks/`. You can also put a folder named `KESTREL` there. It must hold the `shaders` folder.
3. Start the game. Open Options, Video Settings, Shader Packs. Select KESTREL.
4. Pick a preset on the first line of the shader settings. Balanced is the default.

## Presets

| Preset | For | What it does |
|---|---|---|
| Low-end PC | Old computers and laptops | The cheapest set. No light shafts, no ambient occlusion, no bloom, no colored light. Water is flat. |
| Fast | Computers that struggle with Balanced | Water, ambient occlusion and wet weather stay on. No light shafts, no bloom, no colored light. |
| Balanced (recommended) | Most computers | The full look at moderate cost: volumetric clouds, cloud shadows, light shafts, ambient occlusion, bloom and colored light. |
| Quality | Strong graphics cards | Sharper shadows, finer clouds, block light shadows, resource pack materials and sharper water. |
| Ultra | Strong graphics cards and the longest view | The finest clouds, the longest haze start and the longest colored light range. Shadow detail, glow and light shafts stay at Balanced level to keep the frame time in check. |

A preset sets every option except Calm Underwater. Calm Underwater is an accessibility switch.

### What each preset turns on

| Feature | Low-end PC | Fast | Balanced | Quality | Ultra |
|---|---|---|---|---|---|
| Frame time at 1440p | 3.12 ms | 3.52 ms | 4.91 ms | 7.26 ms | 19.36 ms |
| Clouds | Flat | Flat | Fast 3D | Detailed 3D | Ultra 3D |
| Cloud shadows | Off | Off | Simple | Detailed | Detailed |
| Changing clouds | Off | Off | Slow | Slow | Slow |
| Shadow detail | 1024 | 1024 | 1536 | 2048 | 1536 |
| Shadow distance (blocks) | 64 | 96 | 128 | 192 | 192 |
| Contact shadows | Off | Off | On | On | On |
| Haze starts at (blocks) | 48 | 56 | 64 | 80 | 96 |
| Distant shading | Off | Slopes | Slopes and valleys | Slopes and valleys | Slopes and valleys |
| Corner shading (ambient occlusion) | Off | Medium | Medium | High | High |
| Light shafts | Off | Off | Medium | High | Medium |
| Glow (bloom) | Off | Off | Soft, tight | Strong, wide | Strong, tight |
| Water detail | Simple | Detailed | Detailed | Detailed | Detailed |
| Water reflections | Sky only | Sky only | Land and sky | Sharp | Sharp |
| Shore foam | Off | Off | On | On | On |
| Underwater view | Clear sky | Clear sky | Combined | Combined | Combined |
| Wet weather | Off | Puddles | Puddles | Puddles and ripples | Puddles and ripples |
| Plants swaying | Off | Off | On | On | On |
| Colored light | Off | Off | On, 48 blocks, half speed | On, 64 blocks, full speed | On, 64 blocks, full speed |
| Darker room corners (block light shadows) | Off | Off | Off | On | On |
| Resource pack bumps and shine | Off | Off | Off | On | On |
| Nether fog | Fog layers | Fog layers | Fog and lava glow | Fog and lava glow | Fog and lava glow |
| Nether embers | Off | Off | Off | On | On |
| End glowing fog | Off | Off | Low | Medium | High |

## Performance

Frame times at 2560x1440 on an AMD RX 9060 XT (one scene, one run per preset):

| Preset | Frame time | Average FPS |
|---|---|---|
| Low-end PC | 3.12 ms | 321 |
| Fast | 3.52 ms | 284 |
| Balanced (recommended) | 4.91 ms | 204 |
| Quality | 7.26 ms | 138 |
| Ultra | 19.36 ms | 52 |

The method and more numbers are in [docs/PERFORMANCE.md](docs/PERFORMANCE.md).

## Options

The first settings page has the preset and six controls: Overall Brightness, Shadow Detail, Water Reflections, Light Shafts, Colored Light Options and Glow. These pages follow it: Sky and Clouds, Water, Lighting, Weather and Plants, Picture Effects, Nether and End, Comfort Options, and Pack and Mod Support.

- [Player guide](docs/PLAYER_GUIDE.md): what to change for your computer and your taste.
- [Options map](docs/OPTIONS_MAP.md): the contents of every settings page.

## Compatibility and known limits

- Voxy far terrain gets the same sky, clouds and water. Distant Horizons is not supported. The pack has no Distant Horizons programs.
- The cloud layer can look a little different on Voxy pixels than on normal terrain.
- labPBR materials need a resource pack with labPBR textures. Without one, keep Resource Pack Materials off.
- A shader pack cannot fix the Litematica mode "Render Blocks As Translucent". Keep it off.
- TAA is off by default.

## Troubleshooting

- **The pack does not load.** Check that Iris is 1.11.7 or newer. Check that your driver supports OpenGL 4.3 compute shaders. Report the first error line of `latest.log`.
- **The game runs slowly.** Pick Fast or Low-end PC. Lower Cloud Quality and Shadow Detail first. The player guide has a section for slow games.
- **You feel dizzy under water.** Set Calm Underwater to Calm, or set Surface Motion to Off.
- **Something looks wrong.** If your resource pack has no labPBR textures, turn Resource Pack Materials off. To reset all options, hold Shift and click Reset in the shader settings.

When you report a problem, include the pack version, the preset, the GPU and driver, the Iris, Sodium and Voxy versions, and a screenshot.

## Documentation

- [Player guide](docs/PLAYER_GUIDE.md)
- [Performance](docs/PERFORMANCE.md)
- [Options map](docs/OPTIONS_MAP.md)
- [Architecture](docs/ARCHITECTURE.md): how the render passes fit together.
- [Glossary](docs/GLOSSARY.md)
- [Changelog](CHANGELOG.md)

To build a release zip, run `node tools/pack_release.mjs --version <version>`. The checks are in `tools/`: `check_glsl`, `check_options`, `check_voxy` and `check_pack_files`.

## License and credits

You may use, change and share KESTREL. You may also publish a shader pack that is based on it, including for money. The pack must show a visible credit to KESTREL. It must also differ from KESTREL in a way that a player can see. A change that only adjusts values, such as the speed of the clouds, does not make a separate pack. The full terms are in [LICENSE](LICENSE).

The pack runs on Iris, Sodium and Voxy. They keep their own licenses. The pack's own tools generate the noise textures in `shaders/textures/`.

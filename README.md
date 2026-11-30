# KESTREL

KESTREL is a shader pack for Minecraft Java Edition with Iris. It adds a physically based sky, volumetric clouds, animated water, soft shadows and colored block light.

![KESTREL shaders: sunset over open sea](docs/images/sea-sunset.jpg)

## Download and install

1. Install [Iris](https://irisshaders.dev/) and Sodium for your Minecraft Java Edition version.
2. Download the KESTREL zip from the [Releases page](https://github.com/LetsGaming/kestrel/releases).
3. Put the zip in `.minecraft/shaderpacks/`. Do not unzip it.
4. In game, open **Options > Video Settings > Shader Packs**. Select KESTREL and click Apply.
5. Open the shader settings and pick a preset. Balanced is the default.

## Gallery

| | |
|---|---|
| ![A bay at sunset with warm clouds and long shadows](docs/images/bay-sunset.jpg) | ![Volumetric clouds over a bay and far terrain](docs/images/bay-clouds.jpg) |
| ![A cherry grove at noon](docs/images/cherry-grove.jpg) | ![A thunderstorm at dusk with slanted rain](docs/images/thunderstorm.jpg) |
| ![Under water, looking up at the sky through the surface](docs/images/underwater.jpg) | |

Pictures use the Ultra preset, vanilla textures and a hidden interface.

## Features

**Sky and weather**
- Physically based sky with sunsets, moon phases, stars and a faint Milky Way
- Volumetric cumulus clouds that change over time, with cloud shadows on the ground
- Rain, snow, puddles, storm skies and drifting sand and snow

**Light and shadow**
- Soft sun and moon shadows
- Colored light from soul torches, lava, glowstone, froglights and more
- Light shafts, bloom and optional corner shading

**Water**
- Waves, reflections, sun glint, depth colors, refraction and shore foam
- A view up to the sky from under water, and moving sunlight on the bottom

**World**
- Plants that sway in the wind
- Own looks for the Nether and the End
- Voxy far terrain gets the same sky, clouds and water style

**Options**
- Five presets and a short main settings page
- Every option has a tooltip with its performance cost
- Comfort switches for motion and flashes
- Optional labPBR resource pack materials and Litematica support

## Compatibility

| Item | State |
|---|---|
| Iris with Sodium | Supported |
| Voxy | Supported (optional) |
| Distant Horizons | Not supported |
| AMD graphics card | Tested |
| NVIDIA and Intel graphics cards | Not tested |
| Graphics features | OpenGL 4.3 with compute shaders and custom images |

The tested game, mod and card versions are in [Performance](docs/PERFORMANCE.md#method).

## Presets

A preset sets all options at once. It does not change the two underwater accessibility switches (Calm Underwater and Surface Motion).

| Preset | For |
|---|---|
| Low-end PC | Old computers and laptops |
| Fast | Computers that stutter with Balanced |
| Balanced (default) | Most computers |
| Quality | Strong graphics cards |
| Ultra | Very strong graphics cards: the finest clouds and the longest view |

The exact values of each preset come from [tools/options.mjs](tools/options.mjs).

## Performance

> **Needs maintenance.** Update this table after every performance measurement. Source: [docs/PERFORMANCE.md](docs/PERFORMANCE.md), numbers from 2026-11-28. Later changes to the pack are not in these numbers.

2560x1440, AMD RX 9060 XT, one test scene:

| Preset | Frame time | Average FPS |
|---|---|---|
| Low-end PC | 3.12 ms | 321 |
| Fast | 3.34 ms | 299 |
| Balanced | 5.12 ms | 195 |
| Quality | 7.52 ms | 133 |
| Ultra | 15.91 ms | 63 |

Your numbers depend on your hardware, drivers, mods and view.

## FAQ

**Do I unzip the download?**
No. Put the zip itself in `.minecraft/shaderpacks/`.

**The game is slow. What do I change?**
Pick Fast or Low-end PC. Then lower Shadow Detail, Shadow Distance and Cloud Quality.

**Does it work with OptiFine or Distant Horizons?**
KESTREL is made for Iris. OptiFine is not tested. Distant Horizons is not supported.

**The pack does not load, or the screen is black or pink.**
Open `.minecraft/logs/latest.log` and find the first error line. See [Troubleshooting](docs/PLAYER_GUIDE.md#troubleshooting).

**I feel dizzy under water.**
Set Calm Underwater to Calm. Set Surface Motion to Off.

**See-through Litematica ghost blocks do not show.**
A shader pack cannot fix this alone. See [Litematica](docs/PLAYER_GUIDE.md#litematica).

**My resource pack has bumps and shine, but I see none.**
Turn on Pack Bumps and Shine under Mods and Packs. The pack must use the labPBR format.

**How do I reset all options?**
Hold Shift and click Reset on the shader settings screen.

When you report a problem, include the KESTREL version, the preset, the graphics card and driver, the Minecraft, Iris, Sodium and Voxy versions, the first error line of the log and a screenshot.

## Documentation

- [Player guide](docs/PLAYER_GUIDE.md): what to change for your computer and your taste
- [Options map](docs/OPTIONS_MAP.md): what is on each settings page
- [Performance](docs/PERFORMANCE.md): numbers and method
- [Architecture](docs/ARCHITECTURE.md): for developers, with build checks and doc rules
- [Glossary](docs/GLOSSARY.md)
- [Changelog](CHANGELOG.md)

## License and credits

KESTREL is made by LetsGaming.

You may use, change and share it. You may publish a shader pack that is based on it, also for money, if it shows the credit "Based on KESTREL by LetsGaming" with a link to the official page, differs in a way a player can see, and does not use the KESTREL name. You may not offer the unchanged download on another site. [LICENSE](LICENSE) has the full terms, and it decides.

Iris, Sodium and Voxy keep their own licenses. The pack's own tools generate its noise textures.

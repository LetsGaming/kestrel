# Performance

Measured frame times of the five presets. Use them to compare the presets with each other. Your numbers depend on your graphics card, your drivers and your mods.

## 2560x1440

| Preset | Frame time | Average FPS | 1% low FPS |
|---|---|---|---|
| Low-end PC | 3.11 ms | 322 | 283 |
| Fast | 3.25 ms | 308 | 281 |
| Balanced (recommended) | 5.05 ms | 198 | 187 |
| Quality | 7.28 ms | 137 | 131 |
| Ultra | 15.91 ms | 63 | 60 |

## 1920x1080

| Preset | Frame time | Average FPS | 1% low FPS |
|---|---|---|---|
| Low-end PC | 2.27 ms | 440 | 364 |
| Fast | 2.50 ms | 400 | 339 |
| Balanced (recommended) | 3.71 ms | 270 | 239 |
| Quality | 5.58 ms | 179 | 167 |
| Ultra | 11.11 ms | 90 | 85 |

Ultra is a maximum quality preset for strong graphics cards. Its finest clouds cost most of the difference to Quality: the cloud pass takes about 9.4 ms of the 15.9 ms.

## Method

- Graphics card: AMD RX 9060 XT. Windows 11, Minecraft 26.3, Iris 1.11.7, Sodium and Voxy, with a minimal set of performance mods.
- Scene: a hilltop in the Overworld at day, with clouds, trees, water and far terrain from Voxy. The camera stands still.
- Each run waits 60 seconds after the world is ready, so the clouds and the shadow maps are settled, and then measures 60 seconds. Each number is the mean of two or more runs. A run whose 1% low collapses (another program disturbed the machine) is not counted.
- Repeated runs of one preset agree within 0.2 ms. Smaller differences are not real.
- The 1080p runs use a normal window with a 1920x1080 game area.
- The benchmark limits the Iris Max Shadow Render Distance to about the shadow distance of the preset. At the Iris default of 32 chunks, Balanced takes about 0.2 ms more. The other presets are not measured at 32 chunks.
- The benchmark scene has no sand or snow. In a desert view, Drifting Snow and Sand takes about 0.2 ms more at Balanced.
- The first seconds after you join a world can be slower than these numbers.
- Frame time is the mean over the measured minute. The 1% low is the average FPS of the slowest 1% of the frames.

## What the presets change

- **Low-end PC:** no light shafts, no ambient occlusion, no bloom, no colored light, flat water.
- **Fast:** water and wet weather stay on. No light shafts, bloom or colored light.
- **Balanced:** volumetric clouds, cloud shadows, light shafts, bloom and colored light.
- **Quality:** sharper shadows, finer clouds, block light shadows and resource pack materials.
- **Ultra:** the finest clouds and the longest haze start.

See the [player guide](PLAYER_GUIDE.md) for the options behind these presets.

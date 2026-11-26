# Performance

Measured frame times of the five presets. Use them to compare the presets with each other. Your numbers depend on your graphics card, your drivers and your mods.

## 2560x1440

| Preset | Frame time | Average FPS | 1% low FPS |
|---|---|---|---|
| Low-end PC | 3.24 ms | 308 | 251 |
| Fast | 3.71 ms | 269 | 228 |
| Balanced (recommended) | 5.11 ms | 196 | 169 |
| Quality | 7.48 ms | 134 | 118 |
| Ultra | 19.88 ms | 50 | 47 |

## 1920x1080

| Preset | Frame time | Average FPS | 1% low FPS |
|---|---|---|---|
| Low-end PC | 2.33 ms | 429 | 336 |
| Fast | 2.70 ms | 370 | 295 |
| Balanced (recommended) | 3.79 ms | 264 | 221 |
| Quality | 5.53 ms | 181 | 156 |
| Ultra | 13.85 ms | 72 | 66 |

Ultra is a maximum quality preset for strong graphics cards. Its finest clouds cost almost all of the difference to Quality: the cloud pass takes about 12.6 ms of the 19.9 ms.

## Method

- Graphics card: AMD RX 9060 XT. Windows 11, Minecraft 26.3, Iris 1.11.7, Sodium and Voxy, with a minimal set of performance mods.
- Scene: a hilltop in the Overworld at day, with clouds, trees, water and far terrain from Voxy. The camera stands still.
- Each run waits 60 seconds after the world is ready, so the clouds and the shadow maps are settled, and then measures 60 seconds. One run per preset.
- Run to run noise is about 0.3 ms. Differences below that are not real.
- The 1080p runs use a normal window with a 1920x1080 game area.
- The first seconds after you join a world can be slower than these numbers.
- Frame time is the mean over the measured minute. The 1% low is the average FPS of the slowest 1% of the frames.

## What the presets change

- **Low-end PC:** no light shafts, no ambient occlusion, no bloom, no colored light, flat water.
- **Fast:** water, ambient occlusion and wet weather stay on. No light shafts, bloom or colored light.
- **Balanced:** volumetric clouds, cloud shadows, light shafts, ambient occlusion, bloom and colored light.
- **Quality:** sharper shadows, finer clouds, block light shadows and resource pack materials.
- **Ultra:** the finest clouds and the longest haze start.

See the [player guide](PLAYER_GUIDE.md) for the options behind these presets.

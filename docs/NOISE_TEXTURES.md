# Noise textures

This file describes the generated noise textures in `shaders/textures/`. It explains how to regenerate them and how Iris loads them, including 3D textures.

`tools/gen_noise.mjs` generates the 2D textures. `tools/gen_cloud_noise.mjs` generates the 3D cloud noise. Both tools use their own PRNG and no third party data. The output is deterministic: the same seed gives the same bytes.

## Regenerate and verify

```
node tools/gen_noise.mjs                 # write all files, print size and SHA-256
node tools/gen_noise.mjs --seed 42       # different seed (unsigned 32 bit integer)
node tools/gen_noise.mjs --check         # regenerate in memory, compare SHA-256 with disk, exit 1 on mismatch
```

The default seed is 1337. Unknown flags throw an error. The default run takes about 2.5 s. The PNGs use filter 0, zlib level 9 and no ancillary chunks. The byte hashes depend on the zlib build of the Node version. On a different Node major version, `--check` can report a mismatch although the pixels are the same.

## Files

| File | Format | Notes |
| --- | --- | --- |
| `blue_noise.png` | 256x256, 8 bit RGB, R=G=B | Void-and-cluster, sigma 1.5, toroidal, kernel truncated at 8 texels (5 sigma). The rank maps to `floor(rank * 256 / 65536)`. Every value 0..255 occurs exactly 256 times. |
| `blue_noise_rgba.png` | 256x256, 8 bit RGBA | Four independent blue noise textures. Each has its own seed, and none equals `blue_noise.png`. Each is exactly flat. |
| `moon_phases.png` | 512x256 RGBA, 4x2 atlas of 128x128 tiles | Straight (not premultiplied) alpha. Transparent black outside the disk. Antialiased rim. |
| `cloud_shape.bin` | raw 64x64x64 RGBA8, 1048576 bytes | R: Perlin-Worley (Perlin fbm, 3 octaves, mixed with Worley). G, B, A: Worley at 4, 8 and 16 cells per axis (value `1 - F1`, stretched to 0..255). |
| `cloud_detail.bin` | raw 32x32x32 RGBA8, 131072 bytes | R, G, B: Worley at 3, 6 and 12 cells. A: billow Perlin. Ignore A. It is not 255. |
| `*.bin.mcmeta` | `{"texture":{"blur":true,"clamp":false}}` | Linear filter, repeat wrap (see below). |

The moon tiles are in row major order. Tile 0 is at the top left. The order is: 0 full, 1 waning gibbous, 2 last quarter, 3 waning crescent, 4 new, 5 waxing crescent, 6 first quarter, 7 waxing gibbous. Waxing phases are lit on the right. Waning phases are lit on the left. The new moon tile keeps a very faint earthshine, so the disk stays visible.

The cloud volume in `shaders/include/sky/clouds.glsl` reads the `.bin` files. Both files tile. Their lattices are periodic, and `tools/test/gen_cloud_noise.test.mjs` tests this. The layout is `((z * n + y) * n + x) * 4 + channel`. Index x changes fastest.

## shaders.properties

Paths are relative to the `shaders/` folder. Sampler names are free. In GLSL, declare them as `sampler2D` or `sampler3D`.

```
texture.noise = textures/blue_noise.png
texture.deferred.cloud_shape3d = textures/cloud_shape.bin TEXTURE_3D RGBA8 64 64 64 RGBA UNSIGNED_BYTE
texture.deferred.cloud_detail3d = textures/cloud_detail.bin TEXTURE_3D RGBA8 32 32 32 RGBA UNSIGNED_BYTE
```

Repeat the `texture.<stage>.<sampler>` line for every stage that samples the texture. To read blue noise, index with `texelFetch(tex, ivec2(gl_FragCoord.xy) & 255, 0)`. To animate it over time, add a golden ratio offset: `fract(v + 0.61803398875 * frameCounter)`.

## Statistics (seed 1337)

- Blue noise histogram: the minimum count is 256 and the maximum count is 256, so the histogram is exactly flat. All four RGBA channels are also flat. R=G=B in `blue_noise.png`.
- RGBA channel cross correlation (6 pairs): between -0.0009 and 0.0107.
- Spectrum, DFT of four 64x64 crops, DC removed: the energy within frequency radius 6 is 0.024 percent of the total for blue noise. For white noise it is 2.86 percent. The absolute low-frequency energy ratio blue/white is 0.0086. This is about 21 dB lower.
- Worley 3D tileability: the absolute difference between neighboring voxels (max / mean), at the wrapped edge and in the interior:

| Channel | Wrapped edge | Interior |
| --- | --- | --- |
| R (f4) | 17 / 7.95 | 17 / 7.74 |
| G (f4) | 17 / 7.83 | 17 / 7.74 |
| B (f8) | 33 / 14.79 | 33 / 14.86 |
| A (f16) | 65 / 26.51 | 65 / 27.01 |

The wrapped seam is statistically the same as any interior neighbor pair. The channel means are 122 to 124.

## 3D custom textures in Iris

These facts come from the Iris source (branch 26.3).

### Syntax

```
texture.<stage>.<sampler> = <path> TEXTURE_3D <internalFormat> <sx> <sy> <sz> <pixelFormat> <pixelType>
```

- Iris splits the key at the first `.` after `texture.`. The first part is the stage. The second part is the sampler name.
- Iris splits the value on single spaces, so use single spaces only. One part means a PNG. 6 parts mean 1D. 7 parts mean 2D. 8 parts mean 3D.
- The type word is `TEXTURE_1D`, `TEXTURE_2D`, `TEXTURE_3D` or `TEXTURE_RECTANGLE`.
- The internal format, the pixel format and the pixel type are Iris enum names (`RGBA8`, `RGBA`, `UNSIGNED_BYTE`). `R8` with pixel format `RED` also works. The pack uses RGBA8, because the files hold 4 channels.
- Iris resolves the path against the pack root (the `shaders/` folder). The file extension is free. `.bin` and `.dat` are equal.
- Iris sends the bytes unchanged to `glTexImage3D`. Index x changes fastest, then y, then z. There is no row padding.
- Iris does not check the file size against the dimensions. A wrong size fails inside the GL upload. Keep the size equal to `sx * sy * sz * 4`.

### Stages

- The known stage names are `setup`, `begin`, `shadowcomp`, `prepare`, `gbuffers`, `deferred` and `composite`. There is no stage name `final`, `shadow` or `deferred1`. An unknown name only logs a warning.
- `gbuffers` covers all gbuffers programs and the shadow programs. `composite` covers the composite programs and the final program. `deferred` covers all `deferred*` programs. A directive for `deferred` does not apply to gbuffers or composite programs.
- For each stage, Iris renames every global declaration of the sampler name whose type matches (`sampler3D`, `isampler3D` or `usampler3D`). It uses a generated name. A program binds the texture only when its linked shader has that uniform. For this reason, the pack needs one directive line for every stage in which a program declares the sampler. A sampler in a stage without a directive line stays an unbound uniform and reads as black.
- Each directive line creates its own GL texture. Three stages mean three copies. Each copy of `cloud_shape.bin` is 1.1 MB.

### Wrap, filter, mipmaps

- Raw textures use linear filtering and CLAMP_TO_EDGE by default. To get repeat wrap, the file `<path>.mcmeta` must exist with `{"texture":{"blur":true,"clamp":false}}`. This is the reason for the `.mcmeta` files. `tools/check_pack_files.mjs` fails when a `TEXTURE_3D` line has no such file.
- Iris sets the wrap on all three axes.
- There are no mipmaps. The min filter is plain LINEAR. `textureLod` and `textureGrad` give no pre-filtered detail. The shader fades the detail with the pixel footprint.

### GLSL names and declarations

- The sampler name in GLSL must be the exact text after the stage in the key. The declaration must be a global `uniform sampler3D <name>;`.
- The name must not collide with a function or a variable in the pack. `cloud_shape` and `cloud_detail` do collide, because `clouds.glsl` has a function `cloud_detail()`. For this reason the names are `cloud_shape3d` and `cloud_detail3d`.
- To sample, use `texture(cloud_shape3d, p)` or `textureLod(..., 0.0)`. `p` is in repeat units: 1.0 equals one tile. Both calls give the same result, because there are no mips. With repeat wrap, `p = world / period` needs no half texel offset.
- `shaders/include/sky/clouds.glsl` declares `cloud_shape3d` and `cloud_detail3d`. Other files that sample `cloud_shape3d` (`post/dimvol.glsl` and `post/nether.glsl`) declare it themselves.
- The GLSL compiler removes an unused uniform. A declaration that is visible in extra programs costs nothing at run time.

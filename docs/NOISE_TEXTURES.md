# Noise textures

This file describes the generated noise textures in `shaders/textures/`. It explains how to regenerate them and how Iris loads them, including 3D textures.

`tools/gen_noise.mjs` generates the 2D blue noise texture. `tools/gen_cloud_noise.mjs` generates the 3D cloud noise. Both tools use their own PRNG and no third party data. The output is deterministic: the same seed gives the same bytes. Each tool has its own default seed.

## Regenerate and verify

```
node tools/gen_noise.mjs                 # write blue_noise.png, print size and SHA-256
node tools/gen_cloud_noise.mjs           # write the cloud noise files
node tools/gen_noise.mjs --check         # compare with the file on disk, exit 1 on mismatch
node tools/gen_cloud_noise.mjs --check
node tools/gen_noise.mjs --seed 42       # other seed (unsigned 32 bit integer), both tools
```

The byte hashes of the PNG depend on the zlib build of the Node version. On a different Node major version, `--check` can report a mismatch although the pixels are the same.

## Files

| File | Format | Notes |
| --- | --- | --- |
| `blue_noise.png` | 256x256, 8 bit RGB, R=G=B | Void-and-cluster, sigma 1.5, toroidal, kernel truncated at 8 texels (5 sigma). The rank maps to `floor(rank * 256 / 65536)`. Every value 0..255 occurs exactly 256 times. |
| `cloud_shape.bin` | raw 64x64x64 RGBA8, 1048576 bytes | R: Perlin-Worley (Perlin fbm, 3 octaves, mixed with Worley). G, B, A: Worley at 4, 8 and 16 cells per axis (value `1 - F1`, stretched to 0..255). |
| `cloud_detail.bin` | raw 32x32x32 RGBA8, 131072 bytes | R, G, B: Worley at 3, 6 and 12 cells. A: billow Perlin. Ignore A. It is not 255. |
| `*.bin.mcmeta` | `{"texture":{"blur":true,"clamp":false}}` | Linear filter, repeat wrap (see below). |

The cloud volume in `shaders/include/sky/clouds/` reads the `.bin` files. Both files tile. Their lattices are periodic, and `tools/test/gen_cloud_noise.test.mjs` tests this. The layout is `((z * n + y) * n + x) * 4 + channel`. Index x changes fastest.

## shaders.properties

Paths are relative to the `shaders/` folder. Sampler names are free. In GLSL, declare them as `sampler2D` or `sampler3D`.

```
texture.noise = textures/blue_noise.png
texture.deferred.cloud_shape3d = textures/cloud_shape.bin TEXTURE_3D RGBA8 64 64 64 RGBA UNSIGNED_BYTE
texture.deferred.cloud_detail3d = textures/cloud_detail.bin TEXTURE_3D RGBA8 32 32 32 RGBA UNSIGNED_BYTE
```

Repeat the `texture.<stage>.<sampler>` line for every stage that samples the texture. To read blue noise, index with `texelFetch(tex, ivec2(gl_FragCoord.xy) & 255, 0)`. To animate it over time, add a golden ratio offset: `fract(v + 0.61803398875 * frameCounter)`.

## Quality checks

> **Needs maintenance.** These are one time measurements of the default seed output. Measure again if you change a generator or a seed.

- Blue noise histogram: exactly flat.
- Blue noise spectrum: the low frequency energy is about 21 dB below white noise.
- 3D tileability: the difference between neighbor voxels across the wrapped edge is statistically the same as inside the volume.

## 3D custom textures in Iris

> **Needs maintenance.** These facts come from the Iris source (branch 26.3). Check them again after an Iris update.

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
- The name must not collide with a function or a variable in the pack. `cloud_shape` and `cloud_detail` do collide, because the cloud code has a function `cloud_detail()`. For this reason the names are `cloud_shape3d` and `cloud_detail3d`.
- To sample, use `texture(cloud_shape3d, p)` or `textureLod(..., 0.0)`. `p` is in repeat units: 1.0 equals one tile. Both calls give the same result, because there are no mips. With repeat wrap, `p = world / period` needs no half texel offset.
- `shaders/include/sky/clouds/density.glsl` declares `cloud_shape3d` and `cloud_detail3d`. Files outside the cloud code that sample `cloud_shape3d` declare it themselves.
- The GLSL compiler removes an unused uniform. A declaration that is visible in extra programs costs nothing at run time.

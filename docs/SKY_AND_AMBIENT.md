# Sky, ambient light, night budget and fog

This file describes the analytic sky, the sky ambient light, the night visibility budget, the fog and the water sky reflection.

Files: `shaders/include/sky/sky.glsl`, `shaders/include/sky/fog.glsl`, `shaders/include/lighting/ambient.glsl` and `shaders/include/lighting/night.glsl`. The sky needs no extra program or buffer.

## Analytic sky, no LUT pass

The sky is analytic. `sky_radiance` is a few `exp`, `pow` and `mix` operations. The pack evaluates it about three times for each lit pixel (two ambient taps and one fog tap) and once for each sky pixel. This costs less than a LUT fetch plus a separate pass and its three dimension files. A LUT would also need a fixed buffer and a `prepare` program.

The signature `sky_radiance(vec3 dir)` is the seam. A later pass can replace the body with a LUT fetch. The callers do not change.

## Sky (sky.glsl)

- **Day.** The gradient goes from the zenith (0.10, 0.23, 0.60) to the horizon (0.58, 0.70, 0.90). The blend is `exp(-3.4 * elevation)`. Both colors dim with the sun height (factor 0.30 and 0.35 when the sun is at the horizon), so low sun skies are darker.
- **Twilight.** The weight is `smoothstep(-0.28,-0.02,sun.y) * (1 - smoothstep(0.05,0.4,sun.y))`. It is strongest at the horizon. The color is warm orange toward the sun azimuth and violet on the opposite side.
- **Mie halo around the sun.** `pow(cos,12)*0.18 + pow(cos,120)*0.5`, warm.
- **Night.** A cool dark gradient from (0.005,0.009,0.022) to (0.016,0.026,0.052). NIGHT_BRIGHTNESS scales it. The moon illumination scales it a little.
- **Rain.** 70 percent pull to grey.
- **`sun_disk(d)`** draws the whole celestial layer:
  - The sun disc (radiance 12.0, warm near the horizon) and its glow.
  - The moon disc with an analytic phase, 5 percent earthshine, limb darkening and a faint halo.
  - The stars.
  - The angular radius is 0.040 rad times SUN_AND_MOON_SIZE.
- **Moon phase.** `moonPhase` 0 is full and 4 is new. The illumination is `0.5 + 0.5 cos(phase * pi/4)`. The shader shades the disc as a sphere. The light comes from a direction that is rotated by the phase angle in the disc plane. The pack does not use the `moon_phases.png` atlas. It has no sampler, so the code also works in the Voxy path.
- **Stars.** Hashed 3D cells on a sphere of radius 120, rotated by `sunAngle`. 2.5 percent of the cells hold a star. Each star has a random offset, a size of 0.22 cell, a cubic magnitude and one of two color temperatures. Stars show only above the horizon at night and not in rain. Each hemisphere has about 1200 stars.

## Ambient (ambient.glsl) and light and shade

`sky_ambient(n, sky_lm)` works in these steps:

- **Sky color for a normal.** `mix(hor*0.55, top*0.6 + hor*0.4, n.y*0.5+0.5)`. It uses `sky_radiance` at the zenith and at the horizon.
- **Cool desaturated shade.** The color moves 66 percent of the way to a half-strength version of its own hue at equal luma.
- **Face shading.** Top 1.0. Bottom 0.45 (on n.y squared). North-south 0.82. East-west 0.70.
- **Faint cool bounce.** `0.06 * day * (1 - 0.6 up)` of (0.40,0.46,0.55). It is also gated. It brightens sides and undersides.
- **Scale.** 1.25 in the Overworld. The Nether and the End use 2.2 and no desaturation.
- **Floor.** The ambient light is never zero. The final clamp is `max(amb, (0.004,0.005,0.007))`.
- **Typical noon values before the tonemap.** On a top face, the sun gives about 3.0 and the ambient light gives about 0.55. The shade on a top face is about 0.55. The shade on a side is about 0.40. The ratio of lit to shade on a top face is about 6:1.

Other terms:

- `light_color()`: the sun intensity ramps from 45 percent at the horizon to full at sun height 0.35. This gives less glare at sunset. `night_moon_light()` gives the moon color and strength. Rain dims both.
- A small cool tint applies to faces that turn away from the sky (the `cool` term, day only, off in rain). Top faces do not change.

### Skylight gate

The ambient gate in the Overworld is

    s = pow(sky_lm, 0.6) * smoothstep(0.0, 0.2, sky_lm)

| sky_lm | s |
|---|---|
| 1.0 | 1.00 |
| 0.5 | 0.66 |
| 0.3 | 0.49 |
| 0.1 | 0.13 |
| 0.0 | 0.00 |

- The gate keeps trunks and surfaces under canopies readable (sky light about 0.2 to 0.5).
- Caves stay dark. The smoothstep forces the gate to 0 at sky light 0, and the absolute floor `vec3(0.004, 0.005, 0.007)` still applies.
- The shader adds a cool minimum shade on top: `vec3(0.78, 0.92, 1.12) * 0.07 * day_factor * (1 - 0.6 rain) * s`. Fully shaded surfaces with some sky light keep detail and hue.
- The Nether and the End use gate 1.
- The night floor in `night.glsl` has its own gate. It uses `sky_lm^2`.
- To lower the open shade, reduce the constant 0.07 first. Then reduce the exponent 0.6.

## Night visibility budget (night.glsl)

- `night_moon_light()`: `(0.28,0.38,0.60) * 0.12 * NIGHT_BRIGHTNESS * moon phase scale`. The luma is about 0.04.
- `moon_phase_scale()`: 0.6 at new moon to 1.0 at full moon.
- `night_ambient(amb, sky_lm)`: a luma floor of `0.045 * NIGHT_BRIGHTNESS * phase_scale * night * gate`, with `gate = mix(0.2, 1, sky_lm^2)`.
  - The floor scales the existing ambient light up to 4x. It keeps the tint.
  - Then it adds the remainder in a cool blue tint (0.775,1.025,1.40, luma 1).
  - A dark end desaturation of 0.22 fades out between the floor and 3x the floor.
- **Target.** The median luma of open night terrain is 18 to 28 of 255 after the tonemap. The arithmetic:
  1. The ambient floor is about 0.036 (average phase). The moon direct light adds about 0.03 on average. The irradiance is about 0.07.
  2. The median albedo is about 0.12. This gives about 0.0085.
  3. The toe (GRADE_TOE 0.35) scales near-black values by about 0.65. This gives 0.0055.
  4. Gamma 2.2 gives 0.09, or about 23 of 255.
  5. A full moon gives about 26. A new moon gives about 19.
  6. To adjust, change `NIGHT_FLOOR_LUMA` first. Then change the default of NIGHT_BRIGHTNESS.
- The shadow visibility gates the moon direct light. Under roofs, only the floor remains, reduced by the gate.

## Fog and haze (fog.glsl)

`fog_apply(color, pos, dir)` serves vanilla and LOD pixels in the deferred pass and in the forward translucent programs.

**Overworld fog.** Fog multiplies the terrain color by a transmittance `T = exp(-od)` for each channel. The Rayleigh height is 150, the Mie height is 40 and the ground is at y 62. Fog adds in-scatter in the sky color, `(1 - T)`, plus a Henyey-Greenstein sun term.
- HAZE_START delays the start with a smooth ramp.
- Only the last `0.15 * HORIZON_FOG` of LOD_RANGE_HINT melts into the sky. The end of loaded terrain is never a visible line.
- Far terrain keeps its hue, because blue is lost faster than red.
- HAZE_KEEP_COLOR 0 switches to a washed out blend toward the sky color.
- FOG_DENSITY 0 disables the haze. FOG_DENSITY is the "Distance Haze" option.

**Other dimensions and underwater.** The Nether, the End and underwater use a simple exponential fog. The underwater extinction in `fog_apply` works for each channel and scales with `WATER_CLARITY`.

**Sky pixels** (depth 1) pass through `fog_sky(sky, dir)` in `deferred_lighting.glsl`.
- It uses the same `fog_scatter` extinction and in-scatter as terrain. One color function, `fog_color_at`, serves both. The path has a fixed length of LOD_RANGE_HINT. The lowest degrees of sky brighten toward the horizon haze color.
- The weight is `saturate(HORIZON_FOG / 0.75)`. The value 0 disables it.
- It runs before the sun disk and before `cloud_layer`. Clouds near the horizon receive the fogged sky as their blend target.

**Known limits.**
- Fog does not know the sky light. A far cave pixel gets a tint in the sky color. Short cave views make this negligible. A `sky_lm` parameter would fix it.
- `voxy_translucent.glsl` does not apply fog. To add fog to translucent LOD water, include `/include/sky/fog.glsl` and call `fog_apply` with a camera relative position.

## Water

Water reflects `sky_radiance` (mirrored above the horizon) and a one octave version of the `cloud_layer` coverage. The sun shows as a GGX glint, not as the sun disc.

## Options

| Option | Default | Steps | Notes |
|---|---|---|---|
| NIGHT_BRIGHTNESS | 1.0 | 0.5 0.75 1.0 1.5 2.0 | night floor, moonlight, night sky |
| SKY_STARS | on | toggle | |
| SUN_AND_MOON_SIZE | 1.0 | 0.5 0.75 1.0 1.5 2.0 | |
| FOG_DENSITY | 1.0 | 0 to 6 | distance haze |
| HAZE_START | 64 | 0 to 256 blocks | distance where haze starts |
| HORIZON_FOG | 0.75 | 0 to 2 | strength of the horizon melt |
| LOD_RANGE_HINT | 2048 | 512 to 4096 | far terrain range in blocks (no uniform gives the Voxy range) |

## Uniforms

`sky.glsl` declares `moonPhase` (int) behind `#ifndef LOD_PATH`. `moonPhase` is in the `uniforms` list of `shaders/program/voxy.json` and `shaders_forward/program/voxy.json`. If `uniforms.glsl` ever declares `moonPhase`, remove the declaration from `sky.glsl`.

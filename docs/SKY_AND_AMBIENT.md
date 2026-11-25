# Sky, ambient light, night budget and fog

This file covers the analytic sky, sky ambient light, the night visibility budget, fog and the water sky reflection.

Files: `shaders/include/sky/sky.glsl`, `shaders/include/sky/fog.glsl`, `shaders/include/lighting/ambient.glsl`, `shaders/include/lighting/night.glsl`. No extra program or buffer is needed.

## Analytic sky, no LUT pass

The sky is analytic. `sky_radiance` is a handful of exp, pow and mix operations. It is evaluated about three times per lit pixel (two ambient taps, one fog tap) and once per sky pixel. That is cheaper than a LUT fetch plus a separate pass and its three dimension files. A LUT would also add a fixed buffer and a `prepare` program. The signature `sky_radiance(vec3 dir)` is the seam: a later pass can replace the body with a LUT fetch without touching callers.

## Sky (sky.glsl)

- Day: zenith (0.10, 0.23, 0.60) to horizon (0.58, 0.70, 0.90), blend `exp(-3.4 * elevation)`. Both dim with sun height (factor 0.30 and 0.35 at the horizon sun), so low sun skies are darker.
- Twilight: weight `smoothstep(-0.28,-0.02,sun.y) * (1 - smoothstep(0.05,0.4,sun.y))`, strongest at the horizon, warm orange toward the sun azimuth, violet on the opposite side.
- Mie halo around the sun: `pow(cos,12)*0.18 + pow(cos,120)*0.5`, warm.
- Night: cool dark gradient (0.005,0.009,0.022) to (0.016,0.026,0.052), scaled by NIGHT_BRIGHTNESS and mildly by moon illumination.
- Rain: 70 percent pull to grey.
- `sun_disk(d)` is the whole celestial layer: sun disc (12.0 radiance, warm near the horizon) plus glow, moon disc with analytic phase, earthshine 5 percent, limb darkening and a faint halo, plus stars. Angular radius is 0.040 rad times SUN_AND_MOON_SIZE.
- Moon phase: `moonPhase` 0 is full, 4 new. Illumination is `0.5 + 0.5 cos(phase * pi/4)`. The disc is shaded as a sphere lit from a direction rotated by the phase angle in the disc plane. The `moon_phases.png` atlas is not used (no sampler, so the code also works in the Voxy path).
- Stars: hashed 3D cells on a sphere of radius 120 rotated by `sunAngle`, 2.5 percent of cells hold a star, random offset, size 0.22 cell, magnitude cubic, two colour temperatures. They show only above the horizon at night and not in rain. There are roughly 1200 stars per hemisphere.

## Ambient (ambient.glsl) and light and shade

`sky_ambient(n, sky_lm)`:

- Sky colour for a normal: `mix(hor*0.55, top*0.6 + hor*0.4, n.y*0.5+0.5)` using `sky_radiance` at zenith and at the horizon.
- Cool desaturated shade: the colour is pulled 66 percent of the way to a half-strength version of its own hue at equal luma.
- Face shading: top 1.0, bottom 0.45 (on n.y squared), north-south 0.82, east-west 0.70.
- Faint cool bounce: `0.06 * day * (1 - 0.6 up)` of (0.40,0.46,0.55), also gated, brightens sides and undersides.
- Scale 1.25 (Overworld). The Nether and End use 2.2 and no desaturation.
- Never zero: final clamp `max(amb, (0.004,0.005,0.007))`.
- Typical noon values before tonemap: sun on a top face about 3.0 plus ambient about 0.55. Shade on a top face about 0.55 and on a side about 0.40. The lit to shade ratio on a top face is about 6:1.
- `light_color()`: sun intensity ramps from 45 percent at the horizon to full by sun height 0.35 (less glare at sunset). Moon colour and strength come from `night_moon_light()`. Rain dims both.
- A small cool tint is added on faces turned away from the sky (`cool` term, day only, off in rain). Top faces are unchanged.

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

The gate keeps trunks and surfaces under canopies readable (sky light about 0.2 to 0.5). Caves stay dark: the smoothstep forces the gate to 0 at sky light 0, and the absolute floor `vec3(0.004, 0.005, 0.007)` still applies. A cool minimum shade is added on top, `vec3(0.78, 0.92, 1.12) * 0.07 * day_factor * (1 - 0.6 rain) * s`, so fully shaded surfaces with some sky light keep detail and hue. The Nether and End use gate 1. The night floor in `night.glsl` keeps its own gate, which uses `sky_lm^2`. To lower the open shade, reduce the 0.07 constant first, then the 0.6 exponent.

## Night visibility budget (night.glsl)

- `night_moon_light()`: (0.28,0.38,0.60) * 0.12 * NIGHT_BRIGHTNESS * moon phase scale, luma about 0.04.
- `moon_phase_scale()`: 0.6 at new moon to 1.0 at full moon.
- `night_ambient(amb, sky_lm)`: luma floor `0.045 * NIGHT_BRIGHTNESS * phase_scale * night * gate`, `gate = mix(0.2, 1, sky_lm^2)`. The floor scales the existing ambient up to 4x (keeps its tint), then adds the remainder in a cool blue tint (0.775,1.025,1.40, luma 1). Dark end desaturation 0.22 fades out between the floor and 3x the floor.
- Target: median luma of open night terrain 18 to 28 of 255 after tonemap. Arithmetic: ambient floor about 0.036 (average phase) plus moon direct about 0.03 average gives irradiance about 0.07. Median albedo about 0.12 gives about 0.0085. The toe (GRADE_TOE 0.35) scales near-black by about 0.65, giving 0.0055. Gamma 2.2 gives 0.09, or about 23 of 255. Full moon gives about 26, new moon about 19. To adjust, change `NIGHT_FLOOR_LUMA` first, then the default of NIGHT_BRIGHTNESS.
- Moon direct light is gated by the shadow visibility, so under roofs only the floor remains (reduced by the gate).

## Fog and haze (fog.glsl)

`fog_apply(color, pos, dir)` is used for vanilla and LOD pixels in the deferred pass and in the forward translucent programs.

Overworld fog multiplies the terrain color by a per channel transmittance `T = exp(-od)` (Rayleigh height 150, Mie height 40, ground at y 62). It adds sky colored in-scatter `(1 - T)` plus a Henyey-Greenstein sun term. HAZE_START delays the start with a smooth ramp. Only the last `0.15 * HORIZON_FOG` of LOD_RANGE_HINT melts into the sky, so the end of loaded terrain is never a visible line. Far terrain keeps its hue, because blue is lost faster than red. HAZE_KEEP_COLOR 0 switches to a washed out blend toward the sky color. The Nether, the End and underwater use a simple exponential fog. FOG_DENSITY 0 disables the haze. FOG_DENSITY is the "Distance Haze" option.

Sky pixels (depth 1) pass through `fog_sky(sky, dir)` in `deferred_lighting.glsl`. It uses the same `fog_scatter` extinction and in-scatter as terrain (one color function, `fog_color_at`) over a fixed path of LOD_RANGE_HINT, so the lowest degrees of sky brighten toward the horizon haze color. The weight is `saturate(HORIZON_FOG / 0.75)`, and 0 disables it. It runs before the sun disk and before `cloud_layer`, so clouds receive the fogged sky as their blend target near the horizon.

Underwater extinction in `fog_apply` is per channel and scales with `WATER_CLARITY`.

Fog is not told the sky light, so a far cave pixel is tinted with sky colour. Short cave views make this negligible. A `sky_lm` parameter would fix it.

`voxy_translucent.glsl` does not apply fog. Translucent LOD water would need `#include "/include/sky/fog.glsl"` and a `fog_apply` call with a camera relative position.

## Water

Water reflects `sky_radiance` (mirrored above the horizon) and a one octave version of the `cloud_layer` coverage. The sun shows as a GGX glint instead of the sun disc.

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

`moonPhase` (int) is declared in `sky.glsl` behind `#ifndef LOD_PATH`. It is in the `uniforms` list of `shaders/program/voxy.json` and `shaders_forward/program/voxy.json`. If `uniforms.glsl` ever declares `moonPhase`, remove the declaration from `sky.glsl`.

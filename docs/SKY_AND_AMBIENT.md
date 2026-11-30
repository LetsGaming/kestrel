# Sky, ambient light, night light and fog

This file describes the analytic sky, the sky ambient light, the night light, the fog and the water sky reflection. The code holds all colors, strengths and curves. This file says what each part does.

Files: `include/sky/sky.glsl`, `include/sky/celestial.glsl`, `include/sky/fog.glsl`, `include/sky/nether_fog.glsl`, `include/sky/skymap.glsl`, `include/lighting/ambient.glsl` and `include/lighting/night.glsl`, all under `shaders/`.

## Analytic sky

The sky is analytic. `sky_radiance(dir)` is a few `exp`, `pow` and `mix` operations, so the pack calls it directly for sky pixels, ambient light and fog. It needs no lookup texture. The signature is the seam: a later version can replace the body without a change in the callers.

## Sky (`sky.glsl`)

- **Day.** A gradient from the zenith color to the horizon color. Both dim at a low sun.
- **Twilight and sunset.** A warm band toward the sun, a cool band opposite, and an orange pull of the lower sky at a low sun.
- **Sun halo.** A warm Mie style glow around the sun.
- **Night.** A dark blue gradient. `NIGHT_BRIGHTNESS` and the moon phase scale it.
- **Rain.** The sky moves toward a cool grey (`RAIN_SKY_TINT`).
- **Nether and End.** The Nether returns the air color from the biome fog color. The End has its own gradient, horizon glow and island glow.
- **`sun_disk(dir)`** draws the celestial layer: the sun disc with limb darkening and glow, the moon disc with phase, procedural surface and halo, and the stars with twinkle. `SUN_AND_MOON_SIZE` scales the discs.
- **Moon phase.** `moonPhase` 0 is full and 4 is new. The shader shades the disc as a ball (`MOON_SHADING`). It uses no moon texture, so the code also works in the Voxy path.

## Ambient light (`ambient.glsl`)

`sky_ambient(n, sky_lm)` works in these steps:

- A sky color for the normal, mixed from the zenith and horizon radiance.
- In the Overworld, a cool, less saturated shade color.
- Face shading, so a cube reads as lit from above. The Overworld uses `face_shade_hemi`, other dimensions use `face_shade`.
- A sky light gate. It keeps surfaces under tree canopies readable and lets caves go dark.
- In the Overworld, a small cool minimum shade, a day time reduction of the flat ambient share and a warm lift at a low sun.
- The night floor (`night_ambient`) and an absolute floor, so no pixel is fully black.

`light_color()` gives the direct light: the sun (weaker and warmer near the horizon), the moon at night, or the fixed End key light. The Nether has none. Rain dims it.

## Night light (`night.glsl`)

- `night_moon_light()`: the direct moon light. It follows `NIGHT_BRIGHTNESS` and the moon phase.
- `night_ambient(amb, sky_lm)`: lifts dark ambient light to a cool floor (`NIGHT_FLOOR_LUMA`), with less in caves (`NIGHT_CAVE_GATE`), and removes some saturation from the darkest values.
- The goal is that open terrain stays readable away from lamps, also at a new moon. To tune it, change `NIGHT_FLOOR_LUMA` first and `NIGHT_MOON_STRENGTH` second.

## Fog and haze (`fog.glsl`)

`fog_apply(color, pos, dir)` serves the deferred pass, the forward translucent programs and the Voxy translucent program. `pos` is camera relative.

**Overworld haze.** `fog_scatter` multiplies the terrain color by a transmittance for each channel and adds in-scatter in the sky color plus a sun term. Blue is lost faster than red, so far terrain keeps its hue. The density falls with height above sea level.

- `HAZE_START` delays the start with a smooth ramp.
- Only the last part of `LOD_RANGE_HINT` melts into the sky (`HORIZON_FOG` sets how much), so the end of the loaded terrain is never a visible line.
- `FOG_DENSITY` is the Distance Haze option. 0 turns the haze off.

**Other cases.** The Nether uses `nether_fog`. The End uses a height dependent fog toward the sky color. Under water the extinction works for each channel (`water/optics.glsl`). Lava, powder snow, Blindness and Darkness end the view after a short range (`effect_fog`).

**Sky pixels** pass through `fog_sky(sky, dir)` with a fixed path length of `LOD_RANGE_HINT`, so the lowest degrees of sky match the far haze. The order in the deferred pass is: fogged sky, then the sun disk, then the clouds.

**Known limit.** Fog does not know the sky light. A far cave pixel gets a tint in the sky color.

## Water reflection

The sky direction map (`sky/skymap.glsl`, pass `deferred4`) holds the sky and the clouds for the water reflection. The sun shows on water as a GGX glint, not as the sun disc. See `water/surface.glsl`.

## Options

The sky, haze and night options are in [tools/options.mjs](../tools/options.mjs). `LOD_RANGE_HINT` is the far terrain range in blocks, set by the player, because no uniform gives the Voxy range.

## Uniforms

`celestial.glsl` declares `moonPhase` behind `#ifndef LOD_PATH`. Under Voxy, `moonPhase` comes from the `uniforms` list of `shaders/program/voxy.json`. If another file declares `moonPhase`, guard it the same way.

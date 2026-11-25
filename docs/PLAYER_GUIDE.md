# KESTREL player guide

This guide is for everyone. You do not need to know how shaders work. Open the shader menu in game (Options, Video Settings, Shader Packs, Shader Pack Settings). Hover over any option to read what it does. The last words of each tip say how much the option slows the game: none, low, medium or high.

## Step 1: pick a preset

The first button on the main page is the preset. Choose one and start playing.

- **Balanced (recommended).** Good looks and a smooth game on most computers. This is what you get on a fresh install.
- **Quality.** Sharper shadows, finer clouds and sharper water reflections. Pick it if you have a strong graphics card.
- **Ultra.** Like Quality with a longer view and the finest clouds. Pick it only if Quality runs very well for you.
- **Fast.** Fewer effects and a higher frame rate. Pick it if Balanced stutters.
- **Low-end PC.** The cheapest set. Pick it for an old computer or a laptop.

A preset sets every option, so it replaces all your own changes. The one exception is **Calm Underwater**: it is an accessibility switch, and a preset never changes it. Find it on the Underwater page and on the Comfort page.

If you change an option by hand, the preset button shows "Custom". That is normal.

To put every option back to its default, hold Shift and click **Reset** at the bottom of the shader settings screen. This is a feature of the Iris mod, not of the pack. It also resets Calm Underwater.

## Step 2: use the six controls on the first page

Under the preset you find the settings most people want to change.

- **Overall Brightness.** Makes the whole picture brighter or darker.
- **Shadow Detail.** Sharper shadows look better and cost more.
- **Water Reflections.** Shows trees and buildings in the water.
- **Light Shafts.** Beams of sunlight through trees.
- **Colored Light Options.** A page with the switch for colored lights: soul torches and lava tint their surroundings.
- **Glow.** A soft glow around the sun and lamps. Turn it all the way down to switch it off.

## Step 3: open the pages only when you want more

See [OPTIONS_MAP.md](OPTIONS_MAP.md) for a one page list of what is on each page.

- **Sky and Clouds.** Sun, moon, stars, haze and the Clouds page.
- **Water.** How water looks. It has a page for under water.
- **Lighting.** Sun and torch light, shadows, colored lights and light shafts.
- **Weather and Plants.** Rain, puddles and plants that sway in the wind.
- **Picture Effects.** Corner shading, glow quality, colors, automatic brightness and edge smoothing.
- **Nether and End.** The air and sky of the other two worlds.
- **Comfort Options.** See below.
- **Pack and Mod Support.** Fixes for resource packs and mods. Most players never need this page.

## What the Comfort page is for

Some effects can bother some players. The Comfort page collects them in one place.

- **Lightning Flash.** Turn it off if flashing light is a problem.
- **Plants Swaying** and **Sway Speed.** Turn the sway down or off if moving leaves bother you.
- **Heat Shimmer.** The wobble of surfaces near lava in the Nether.
- **Calm Underwater.** One switch that reduces the wobble and flicker under water and when you swim up. Turn it on if you get dizzy. It also appears first on the Underwater page. This double listing is intended.
- **Underwater Wobble.** The slow warp of the view when you swim. Calm Underwater turns it off.
- **Wet Lens After Diving.** Water drops on the screen after you leave the water.

## If the game runs slowly

1. Pick Fast, or Low-end PC for an old computer.
2. Lower **Shadow Detail** and **Shadow Distance** (Lighting, then Shadows).
3. Lower **Cloud Quality** (Sky and Clouds, then Clouds). The 3D clouds are the most costly single effect.
4. Set **Water Reflections** to Sky only.
5. Turn **Colored Lights** off (main page, then Colored Light Options).

Options marked "Cost: none" do not help your frame rate. Do not bother with them.

## If you want a calmer look

- Set **Lightning Flash** and **Heat Shimmer** to Off.
- Set **Plants Swaying** to Off, or lower the **Sway Speed**.
- Set **Calm Underwater** to Calm. It covers the underwater wobble, the wet lens and the flicker.
- Keep **Smooth Jagged Edges** on Off or Fast. Smooth can leave faint trails behind fast movement. It is off by default.

## Weather

- **Wet Weather** sets puddles and rain ripples. **Puddle Amount** sets how much flat ground is covered in heavy rain.
- **Rain Style** gives each drop its own length, width and brightness.
- **Rainy Sky Color** darkens the sky and clouds while it rains.

## More lighting and picture options

- **Distant Shading** (Lighting, then Shadows) shades land beyond the shadow range, so far slopes and valleys do not look flat.
- **Contact Shadows** adds small shadows where objects touch the ground close to you. **Shadow Softness** sets how soft shadow edges are near you.
- **Light Shaft Strength** and **Dawn and Dusk Boost** (Lighting) tune the light shafts.
- **Light Color Distance** (Colored Light Options) sets how far away colored light fades to warm light.
- **Torch Light**, **Held Torch Light**, **Glowing Leaves** and **Light Block Glow** change block and item lighting.
- **Corner Shading Power** sets how dark corner shading is. **Texture Softness** softens harsh speckle in leaf and ground textures.
- **Soften Near Water** tones down water that looks too bright and like paint in strong sun.

## Nether and End

- **Nether Air.** Plain is the plain game fog. Fog layers adds layered haze. Fog and lava glow (the default in Balanced, Quality and Ultra) adds lava glow to the haze. Full 3D fog is the thickest. **Nether Air Strength** scales all of these at once.
- **Nether Embers** adds rising sparks. **Heat Shimmer** is on the Comfort page.
- **End Sky Glow**, **End Stars**, **End Lighting Style** and **End Island Glow** change the look of the End sky and light.
- **End Void Fog** blends far islands into the dark.
- **End Glowing Fog** adds drifting violet fog in the void. Higher levels are thicker and cost more.

## Sky, haze and clouds

- **Distance Haze**, **Haze Starts At** and **Horizon Haze** (Sky and Clouds) set how far land fades into the air and how it melts into the sky. The lowest Distance Haze value turns the haze off.
- **Moon Shading** draws the moon as a ball with phases.
- **Cloud Shadows** (Clouds page) lets clouds shade the ground. **Cloud Shadow Range** and **Cloud Shadow Darkness** tune them.

## Cloud height and tall builds

- **Cloud Height** sets where the clouds float. The first value follows the game.
- **Cloud Amount** sets how much of the sky the clouds cover.
- **Night Cloud Density** sets how solid clouds look at night. Dense gives dark thick cores with bright moonlit edges.
- For a tower, pick a height well above the top of your build.
- **Raise Clouds Up High** lifts the clouds when you build very high, so they stay above you.
- **Changing Clouds** (Sky and Clouds, then Clouds). Slow is on in Balanced, High and Ultra: clouds grow, thin out and fade over minutes, and build up in rain. Lively changes twice as fast. Off keeps the shapes fixed and is the default in Low and Lean. The cost is low.

## Under water

All of these are on the Underwater page. They change nothing above water.

- **Calm Underwater.** Reduces the wobble and flicker under water and when you swim up. Recommended if you get dizzy. Minecraft's own Distortion Effects slider is separate.
- **Surface Motion** (default Calm). Works with Sky From Below set to Combined. Sets how fast the waves on the surface move. Calm is slow. Normal uses the full wave speed. Off freezes the wave pattern so that nothing moves, which helps if moving water makes you dizzy. A profile does not change it.
- **Surface Visibility** (default Medium). Works with Sky From Below set to Combined. You see the whole sky and the sun through the water surface, and a soft bright edge shows where the surface is. High makes the edge clearer, Low makes it fainter. The deeper you swim, the dimmer and softer the view up becomes. Close to the surface the ripples are stronger.
- **Sky From Below** (default Combined). The sky you see when you look up under water. Combined (recommended) shows the whole sky with a readable surface, see Surface Visibility. Clear sky shows the whole sky with no visible surface. Natural has a soft edge, and the view up is clearer the closer you swim to the surface. Wavy circle bends the sky with the waves and has a hard edge. Hard circle has a hard edge and a bright rim. Soft fade is the oldest look. Low and Lean start with Clear sky. Two more entries, Physical edge and Physical edge, clear near surface, are marked as tests.
- **Surface Ripples.** How strong the ripples look from below. They work with Wavy circle and Natural.
- **Surface From Below** (default Full mirror in Balanced, High and Ultra; Faint hint in Fast; Flat dark in Low-end PC). What the surface shows outside the sky circle. Flat dark is one color. Faint hint is the water color with a blurred trace of the scene. Screen mirror mirrors what is on screen and needs Water Reflections above Off. Full mirror keeps a memory of what you saw before, so look down for a moment first. Full and screen mirror uses both and also needs Water Reflections above Off.
- **Surface Mirror Detail** (default High). How sharp the full mirror looks. High looks very good and costs a little more. Low-end PC uses Normal. A change needs a shader reload.
- **Underwater Range** (default Far). How far you can see when you swim. Short is the old look. Water Murkiness on the Water page still applies.
- **Dancing Sunlight** (default on). Moving patches of sunlight on the bottom. Only by day and only while you are under water.
- **Sunlight Strength** (default Soft). How strongly those patches brighten and darken the bottom.

Five more underwater options have no button and work from the options file: UNDERWATER_CONSISTENT, UNDERWATER_WINDOW_FILTER, UNDERWATER_DEPTH_TINT, UNDERWATER_FOG_MODEL and UNDERWATER_MAP_SMOOTH.

## Litematica

- Without an addon, the see-through ghost block mode of Litematica stays invisible. A shader pack cannot fix this. Keep **Litematica Support** on in this case.
- Optional addon: schematic-shader-fix 1.2.0 (https://github.com/mmueller96/schematic-shader-fix). With it, see-through ghost blocks show. Turn **Litematica Support** off when you use it, or the ghost blocks get a cyan tint.
- The addon patches Iris internals. Keep exactly version 1.2.0 and do not update it by itself.

## Far terrain mods

- Set **Far Terrain Mod Range** (Sky and Clouds) to the range of your Voxy or Distant Horizons setting. The haze then ends where the world ends.
- Far terrain gets the same haze and sky, but clouds can look a little different far away.
- Distant Horizons support exists but is untested in game.

## Troubleshooting

**The shader fails to load, or the screen is black or pink.**
1. Open `.minecraft/logs/latest.log`. Search for `KESTREL`, `error` or `compile`. The first error line names the program.
2. Pick the Balanced preset again, or hold Shift and click **Reset** at the bottom of the shader settings screen.
3. Close the game. Delete the option file of the pack in `.minecraft/shaderpacks/` (a `.txt` file with the pack name). Start again.
4. Turn **Pack Bumps and Shine** off and set **Cloud Quality** to Flat. Check if the error goes away and report which option fixed it.
5. Update the graphics driver. The pack needs compute shaders (OpenGL 4.3). It was tested only on an AMD RX 9060 XT. On any other GPU, report the GPU, the driver version and the first error line of `latest.log`.

**An option does nothing.**
- If you edit the option file by hand, write 0 or 1 for off and on. Never write true or false. Iris ignores them.
- Some options need another option to be on. The tip says so, for example "Needs Colored Lights on".

**Far terrain looks wrong with Voxy.** Check **Far Terrain Mod Range** first.

# Changelog

## Unreleased

### Fixed
- Lava, glowstone and other light blocks glow in the far terrain of Voxy too.
- Far ice and stained glass no longer look like water.
- The Corner Shading tooltip says that it works in the Overworld only.
- Leads no longer glow in the dark with Litematica Support on, and lines now take the haze.
- With Water Detail Simple, loaded water and far water now look the same, without a step between them.
- Open water no longer shows a ring where the shadow of the loaded chunks switched off early.
- With reflections off, the clouds mirrored in the water no longer end in a line where far terrain begins.
- At sunset and sunrise the clouds no longer switch to moon light while the sun is still up.
- Peaks and tall builds inside the cloud layer are now behind the clouds instead of clear in front of them (not at the Flat cloud quality).
- The light of a held item no longer goes missing far from the world origin (beyond 30000 blocks).
- Colored light is no longer stopped by the sides of slabs and the tops of fence posts.
- Conduits and ender chests now give colored light.
- The glow of a removed light now fades in the same time at every frame rate.
- The world border is visible again.
- Wide bloom sits on its light source at view sizes that are not a multiple of 32, such as 1920x1080.
- Smooth Edges: Smooth no longer shows color bands in smooth gradients.
- Nether embers no longer change when you cross certain block coordinates.
- Cloud detail follows the screen height and the field of view, so it no longer fades too early at 4K.
- Snow is no longer stretched and thinned by the rain style.
- Smooth Edges: Smooth keeps its precision while you move far from the world origin.

## 1.1.0 - 2026-12-02

### Highlights
- Cloud bottoms are no longer one flat line. They hang at different heights, by day, at night and in rain.
- Smooth Edges is steady and sharp with a still camera.
- Stars turn with the sky, the enchantment glint shows on held items, and the colored light fades out at the edge of its window.
- Far terrain without a far terrain mod melts into the sky: set Far Terrain Mod Range to None.
- A faster bloom, no wasted work in the Nether, the End and far water.
- Tested on Minecraft 26.3 with Iris 1.11.7.

### Fixed
- Cloud bottoms hang at different heights in every weather and at night (the march started at the cloud base and the base noise could only lift).
- Smooth Edges: the history is read at the pixel position, which removes the shimmer and the soft edges of a still camera.
- The stars rotated the wrong way and showed on the moon disc.
- The enchantment glint was missing on held items.
- Colored light ended in a step 32 blocks above and below you, and kept ghost light after a climb or a fall.
- Water seen through glass or ice no longer gets the water pass of the pane.
- The wet lens after diving no longer strobes late in a session.
- Without a far terrain mod the loaded land ended in a hard line: Far Terrain Mod Range has a value None (render distance).
- The haze is thicker for a camera below sea level that looks up.
- Rain no longer takes back a choice for less color.
- Waterfalls get no screen reflection of a flat surface.
- The AO radius follows the screen height, so near AO has the same size at every resolution.
- An empty respawn anchor no longer gives light.
- Drifting snow and sand no longer jump once per hour.
- The water waves end before the loaded chunks at a render distance under 9 chunks.
- Without Litematica Support the lines and block outline no longer take the blend of the game.
- Tooltips and the README now match the code.

### Changed
- The shadow compatibility switch is on the Mods and Packs page.

### Removed
- Raise Clouds Up High (hidden, off in every preset, and it could not keep the clouds above the player).

### Perf
- Bloom gathers with 12 taps instead of 27: the grade pass is 0.07 to 0.10 ms faster at 1440p on an RX 9060 XT.
- The AO pass runs in the Overworld only. Far chunk water skips the sky map and depth reads, and the screen reflection returns early beyond 150 blocks. The sky map skips texels that no reader can reach, the shadow filter uses one sine and cosine, and the cloud shadow map is not marched at night and in rain. These give the same picture; their saving was not measurable in the test scenes.
- The new cloud bottoms cost more: 0.07 to 0.15 ms at Balanced and up to 1.2 ms at Cloud Quality 3 and Ultra.

## 1.0.0 - 2026-11-30

### Highlights
- First release of Solane, a shader pack for Minecraft Java Edition with Iris.
- Volumetric clouds that change over time and shade the ground, a sky with sunsets, moon phases and stars, and rain, snow, puddles and drifting sand.
- Animated water with reflections, shore foam, and a view up through the surface from under water.
- Soft shadows, colored block light, light shafts, bloom, and own looks for the Nether and the End.
- Voxy far terrain gets the same sky, clouds and water style.
- Five presets from Low-end PC to Ultra. Balanced is the default.
- Works with Iris and Sodium. Distant Horizons is not supported. Tested on an AMD graphics card only.

### Added
- Drifting sand and snow: low streamers move over open desert sand and snowfields with the wind, stronger in rain and storms. The new Drifting Snow and Sand option (Off, Subtle, Strong) is on from Balanced up.
- Lit redstone ore, copper torches and copper lanterns now give colored light. Copper bulbs and lanterns tint softly by oxidation stage.
- Powered redstone wire glows red in the dark. The new Redstone Wire Glow option on the Colored Light page turns it off.
- Weak colored lights, such as the redstone torch, are now clearly visible. The redstone lamp keeps the natural warm light.
- Ultra uses the same values as High for Colored Light Updates and Darker Room Corners.
- Changing Clouds option (Off, Slow, Lively): clouds slowly grow, thin out and fade over minutes, and build up when rain starts. Slow is now the default in the Balanced, High and Ultra presets. Low and Lean keep the cloud shapes fixed.
- Clouds no longer jump to a new pattern once per hour of play. The old and new patterns now blend over six seconds.
- New underwater view "Combined" (now the default for Sky From Below): you see the whole sky, the clouds and the sun through the water surface, inside and outside the bright cone of the Snell window. The cone keeps a soft physical edge that the waves bend: the sky inside it keeps its colours, a soft bright ring marks the boundary, and the water around it is darker and bluer. The cone fades with depth and is nearly gone at about 12 blocks. A soft glow surrounds the sun.
- The surface is a calm wave pattern: soft light and dark patches and faint crest lines over the whole view, large overhead and compressed toward the horizon, with a few pixels of bending. The waves fade slowly with depth and are gone by about 12 blocks. The picture never shifts as a whole.
- New option Surface Visibility (Low, Medium, High) sets how strong the waves, the sun glitter, the cone edge and the darker water outside the cone are.
- New option Surface Motion (Off, Calm, Normal) sets how fast the surface waves move. Calm is the default. Off freezes the pattern, so nothing moves. It is not changed by the profiles, like Comfort Mode.
- Cloud Shadows (Off, Simple, Detailed) darken the ground under clouds. They come from a map of the cloud layer around the camera and reach about 1500 blocks, so far land and Voxy terrain get cloud shadows that move with the clouds. Balanced uses Simple. Quality and Ultra use Detailed. Low-end PC and Fast have them off. Cloud Shadow Darkness sets how dark they are.
- Cloud colour changes smoothly through dusk and dawn instead of jumping from white to pink. Small clouds in clear sky get inner structure, a flat base and a bright lit edge. Both are always on.
- Thunderstorms look dark and heavy, with a lower, thicker, grey green cloud deck. The new Lightning Flash option (Off, Normal, Strong; on the Comfort page) lights clouds and sky when lightning strikes. It is off by default.
- Leaves, grass, flowers, crops, vines, kelp, seagrass and lily pads sway in the wind, and their shadows move with them. Plants Swaying (Off, Normal, Strong) and Sway Speed set it. It is off at Low-end PC and Fast.
- Glowing Leaves: leaves glow with the sun behind them. A faint warm fill in shadows is always on. Shadow Softness (Sharp, Normal, Soft) gives a smoother shadow filter. Shadows on Slopes (slope based depth bias) works from the options file. All default to the old look.
- The ground gets brighter and warmer when the sun is low, and the clouds dim a little. It is always on.
- Held Torch Light: held torches and other light items light the area around you.
- The End has a sky with horizon airglow (End Sky Glow), a violet glow and key light that point at the main island (End Island Glow, End Lighting Style), soft island lighting with a faint rim, End Void Fog that matches the sky, and coloured End Stars. End Glowing Fog adds drifting glowing patches in the void. Each has an option to restore the old look.
- The Nether and the End load their own shader programs by dimension id, which also works on servers that report the dimension by name.
- Far Water Waves option (default On): distant Voxy water has a soft swell, patches of deeper and shallower water and a less saturated colour that matches the near water. Turn it off for the old flat far water.
- Underwater: Calm Underwater (Normal, Calm) reduces the wobble and flicker under water and when you swim up. It is recommended if you get dizzy. Underwater Range (Short, Farther, Far) sets how far you see when you swim and brightens the view a little. Dancing Sunlight (on by default) adds moving patches of sunlight on the lake bed by day, and Sunlight Strength scales their contrast.
- Wet Lens After Diving (on the Comfort page) lets drops slide down the screen for a few seconds after you leave the water.
- Litematica Support (Mods and Packs page, default On): ghost blocks of the Litematica mod are sharp instead of blurry, and its overlay boxes, outlines and lines are drawn as plain colour with alpha. The Litematica mode "Render Blocks As Translucent" cannot be fixed by a shader pack: keep it off.

### Changed
- Under water, the surface carries fine moving ripples of light, so it reads as a surface close above you (Combined view). It costs about 0.03 ms while you are under water.
- The settings menu is shorter. The main page keeps its six controls and now also links to Shadows. The Clouds and Colors pages are merged into Sky and Clouds and Picture. Fine tuning entries have no button now: Haze Starts At, Cloud Shadow Darkness, Raise Clouds Up High, Moon Shading, Rain Style, Soften Near Water, Far Water Waves, Glass Reflections, Surface Ripples, Open Water Shading, Underwater Range, Sunlight Strength, Light Color Spread, Light Color Updates, Darker Room Corners, Dawn and Dusk Boost, Corner Shading Power, Boost Dull Colors, Screen Color Fix, Nether Air Strength, End Sky Glow, End Stars, End Lighting Style and End Island Glow. A saved value of these still applies and the preset then shows "Custom". Pick a preset, or hold Shift and click Reset, to clear it. Saved values of the former hidden tuners (such as TAA_BLEND or GRADE_TOE) no longer apply.
- A slime or another translucent mob very close to you keeps its see through shell. It was drawn like your own hand before.
- Under water, the sky now fades into the water colour the farther the surface is along your view (Combined view).
- Daylight has more contrast: the sun is stronger, the shade light is weaker and cloud shadows are lighter.
- Water seen from above is deeper and bluer, most visibly at sunset. The underwater view is unchanged.
- Corner shading is off by default in the Fast and Balanced presets.
- Ultra now includes every setting of Quality, plus the finest clouds, the longest haze start and the longest End fog.
- Nether embers are real particles in the air: they have depth and pass by as you move.
- In the Nether, close lights stay crisp and the glow grows with distance.
- Redstone blocks give a soft red light (part of the Redstone Wire Glow option).
- Under water you can see the whole sky and the clouds, fading into the water colour toward the horizon. This is Clear sky under Sky From Below, the default at Low-end PC and Fast.
- The shader settings menu is rebuilt. The first page has the preset and six simple controls. Sky and Clouds, Water, Lighting, Weather and Plants, Picture Effects, Nether and End, Comfort Options and Pack and Mod Support are separate pages. Shadows are a sub page of Lighting.
- Every option has a short plain tooltip that ends with its cost (none, low, medium or high), and every choice has a readable name. Titles are shorter so they fit. Every slider tooltip says which end is more.
- The presets are now called Low-end PC, Fast, Balanced (recommended), Quality and Ultra. A fresh install matches Balanced exactly: Distant Shading, Contact Shadows and End Glowing Fog are on at their Balanced levels.
- The Comfort Options page collects Lightning Flash, Plants Swaying, Heat Shimmer and the underwater effects that can bother some players. Calm Underwater is on both this page and the Underwater page on purpose.
- The Colored Lights switch lives on the Colored Light Options page, which the main page opens. Eye Adaptation and Smooth Jagged Edges sit on the Picture Effects page.
- Many options have plain new titles, for example Boost Dull Colors (was Vibrance) and Smooth Jagged Edges (was Smooth Edges (TAA)). Many fine tuning options have no button and work from the options file.
- Merged overlapping options. Smooth Jagged Edges has Off, Fast and Smooth. Night Light has five steps from Very dark to Very bright and replaces four night options. Shadow Softness is the one shadow edge option, and Shadow Detail also picks the shadow filter. Cloud smoothing follows Cloud Quality. Defaults and all five presets look the same as before. Far Land Color, puddle look and soft rain rings are now hidden and work from the options file.
- Clouds are rebuilt. Separate round cumulus masses with clear gaps, flat bases, bright tops and grey undersides, fine cauliflower detail, soft feathered edges, a thin patchy layer and high fibres above. Rain skies are a layered storm deck, night clouds are lit by the moon. Clouds cost more frame time than before. Cloud Quality has four tiers (Flat, Fast 3D, Detailed 3D, Ultra 3D) and sets the cost. The Cloud Style and Cloud Noise Source options are removed.
- Night clouds take the blue of the night sky instead of looking like grey smoke. Night Cloud Density (Soft, Normal, Dense; default Soft; Clouds page) sets how dense the cores are. Normal and Dense give a darker core with brighter moonlit edges. Soft is the older hazy look. The dusk glow no longer tints cloud haze after sunset. Day clouds are unchanged.
- The moon looks like a ball: soft edge between the lit and dark side, a gentle fall off toward the rim, stronger dark patches and faint light on the dark side. The lit side of the half and crescent moon stays bright, and the full moon keeps a soft darker rim. Moon Shading (Flat, Round) brings the flat disc back with Flat.
- The Nether air is rebuilt from scratch. The old lava haze, steam and the old Nether fog, ambient, bloom and plume options are gone. One option, Nether Air, has four levels: Plain, Fog layers (layered height and distance fog with the biome colours), Fog and lava glow (a wide lava glow in the air, the default) and Full 3D fog (a soft ash volume). The fog darkens and replaces the scene, so it no longer fills the view with a speckled brown mass, and it is steady with Smooth Jagged Edges off. Nether Air Strength scales all of it. New options Nether Embers and Heat Shimmer are off by default. The Overworld and the End are not changed.
- Rain looks more like rain: softer puddle edges with subtle ripples, a darker blue grey sky and clouds in rain (Rainy Sky Color: Off, Medium, Strong) and wider, fainter rings on water. Puddle looks and ring softness work from the options file. No effect in dry weather.
- New underwater defaults: Underwater Range Far, Sunlight Strength Soft. Underwater Range, Dancing Sunlight and Sunlight Strength have plain names.
- Water: Calm Water Ripples and Soft Reflection Edge are always on. They remove marbled swirls and blend the hard line where the sky reflection ends. Soften Near Water (default 0.15) lowers the cyan of near water. Near waves move more calmly and ripples fade with distance.
- The sky seen in water redraws one quarter of the map per frame while the camera is still. The look is the same and it saves about 0.1 ms per frame. It is always on.
- God ray samples along one ray no longer move together and the upsample follows depth edges, which breaks up light columns under trees and smears around poles.
- The glow is a little wider in the Balanced preset.

### Fixed
- Lava and powder snow now fill the view when your head is inside them, and the Blindness and Darkness effects now hide the distance.
- Resource packs with labPBR normal maps are no longer lit upside down along the vertical axis of the texture.
- labPBR resource packs: surfaces that only have emission data (no smoothness or reflectance) now glow.
- The thin high clouds no longer disappear when you fly or climb above the main cloud layer.
- Star twinkle, the enchantment glint pulse and Nether embers no longer jump once per hour of play.
- The surface waves seen from below with the Combined sky, and the shimmer on puddles, no longer jump once per hour of play.
- Surface Visibility and Surface Motion now say in their tooltips that they do nothing with Sky From Below set to Clear sky.
- Under water with Sky From Below set to Combined, the surface waves now stay fixed to the water surface when you move, and the finest ripples fade out earlier in the distance.
- Light shafts no longer shimmer from frame to frame unless Smooth Jagged Edges is set to Smooth. The same holds for End Glowing Fog with Smooth End Fog off.
- Water keeps its tint when Water Bending is off and Water Reflections is set to Sky only.
- Distant water on raised lakes (Voxy) now reflects the sky at the right angle.
- Cloud shadows turned on in the Low-end PC or Fast preset now look like the shadows in the other presets. They were about twice as dark and ignored Cloud Shadow Darkness.
- Cloud Shadows set to Detailed now follows the small clouds again. It looked the same as Simple.
- Copper torches and copper lanterns now glow at the flame, like other torches and lanterns. The copper frame stays normally lit.
- Presets without corner shading now light leaves: shaded trees no longer turn near black. In Fast and Balanced, Glowing Leaves had no effect since corner shading was switched off, and Low-end PC never had it. It costs about 0.1 ms in dense forest at Balanced.
- Quality preset: the straight vertical seam in the clouds is gone. It costs about 0.2 ms.
- Redstone blocks and powered redstone wire now give a red glow under open sky as well as indoors, and the glow is stronger. It shows clearly at night and indoors and only faintly by day.
- Sunlit snow, quartz and other white blocks no longer turn into flat white in daylight. Very bright areas are now compressed gently.
- The Iris Max Shadow Render Distance slider is no longer locked. At its default of 32 chunks, Balanced takes about 0.2 ms more than at 8 chunks, its own shadow distance; lower the slider to get that back.
- Balanced preset: a straight vertical seam no longer appears in the clouds. It costs about 0.1 ms.
- Nether Atmosphere at its highest level: the haze no longer drifts a few pixels down and to the left.
- Quality preset: clouds are sharp again. A buffer size rounding error smeared them upward, most at the top of the screen.
- The thin high cloud layer no longer shows as flat round discs with bright rims; it now breaks into ragged patches.
- Copper lights keep their warm color; the oxidation stage tints them only slightly.
- Lit redstone ore reads clearly red.
- The sun glint on calm water no longer clips to a flat white column at low sun.
- With adaptive exposure on, bloom now follows the exposure, so lamps and the moon glow properly at night.
- Far water seen through Voxy no longer flashes pale while you walk or run. With view bobbing, the far water used to flip between blue and pale grey on every step, with a visible seam to the nearby water. It now keeps one steady color and matches the nearby water better.
- The cloud layer no longer costs about 2.4 ms extra in the first seconds after you join a world. The old cross-fade ran the cloud field twice, and now it is short.
- Water waves no longer jump once per hour of play.
- Ambient occlusion no longer shows a dot pattern around torches. Lamp light is left out by default. Corner Dark By Lamps brings it back from the options file.
- Cloud edges no longer flicker with a changing dot pattern.
- The first person arm and held items are opaque, no longer black or shadowed, and show the skin. Water reflection, refraction and tint skip them, and held glass stays translucent.
- Copper golem eyes glow again. Eye Glow Strength sets the brightness and works from the options file.
- Smooth End Fog removes dark speckle from the End Glowing Fog. Block edges stay sharp.
- The night sky has fewer contour lines at cloud edges and around the moon. The moon has a soft halo, and the night horizon haze is blue instead of purple.
- Dense night cloud cores are darker than the lit edges. Before, core and edge came out at the same flat grey. Edges and the glow toward the moon stay bright. Soft and day clouds are unchanged.
- Far water: no pale streaks over player armor, a smaller seam between chunk water and Voxy water (Hide Far Water Line), a calmer flickering stripe where chunk water meets Voxy water while you move, no white flicker toward the sun glint, no white flash on loaded sea water (Big Waves Close Up brings the old look back), fewer horizontal streaks in lake reflections, and far water compiles again with Voxy.
- Calm Underwater keeps the contrast and the colour of the sky and the clouds in the window. Only the brightest part is bent toward the water brightness, so the window is no longer flat grey.

### Removed
- Underwater menu: Sky From Below keeps only Clear sky and Combined (Soft fade, Hard circle, Wavy circle, Natural and both Physical edge values are gone). Surface Mirror Detail is gone. Surface From Below is now Open Water Shading with Flat dark and Depth shaded (Faint hint, Screen mirror, Full mirror and Full and screen mirror are gone). Underwater Wobble no longer has Sky only. Presets look the same.
- The hidden Corner Dark By Lamps option is removed. Lamp and torch light stays free of ambient occlusion, as before.
- The hidden option for steadier far water glint is removed. It had no visible effect.
- The hidden option for a different shadow bias on slopes is removed. It had no visible effect.
- The hidden Hide Far Water Line and Big Waves Close Up options are removed. They had no visible effect.
- Removed the unused Cloud Detail option and three glowing eye test options. The picture does not change.
- Removed 16 options that only switched a fix or a finishing touch that is always wanted: soft mirror edge, calm water ripples, keep hand clear, glowing eyes, stray dot fix, grain pattern source, smooth cloud dusk, night cloud color, small cloud detail, warm shade bounce, cool shade tint, shade contrast, low sun ground light, low sun color, soft bright and dark, hide sky stripes. The look you get by default does not change.
- The Glow Quality (bloom quality) option is removed. Every preset with glow now uses the wide and soft glow, which is also the faster one.

### Perf
- The reflected sky is no longer recomputed while you are under water, which saves graphics card time.
- Ultra is noticeably faster in cloudy views (about 23 percent more frames per second at 1440p on the test card): its clouds are computed at a slightly lower resolution, with no visible difference in still pictures.
- Balanced saves about 0.35 ms per frame on an open view at 1440p, and Quality about 0.7 ms.
- Clouds are no longer calculated behind terrain, which helps most in views with hills or trees above the horizon.
- Ultra saves several milliseconds per frame.
- Rain is slightly cheaper.


## Development notes before 1.0.0

### Added
- Realistic cumulus clouds with flat bases, bumpy sunlit tops, soft shaded undersides, silver linings and sunset colors; a Cloud Quality option (flat layer, or volumetric at two detail levels), Cloud Amount, Cloud Height and a half resolution cloud pass that keeps the cost low.
- Clouds cast soft shadows on the ground and through light shafts (Cloud Shadows option).
- Distance haze that keeps the color of faraway terrain: Distance Haze, Haze Start Distance, Horizon Fog, Terrain Color Through Haze and Far Terrain Range options, with a smooth fade of the world edge into the sky.
- Water with animated waves, sky and cloud reflections, a sun glint, depth colors, refraction and an underwater view with a bright sky window (Water Quality, Wave Strength, Water Clarity, Water Refraction and Underwater Distortion options); glass and stained glass now tint what is behind them.
- Bloom with intensity and quality options, volumetric light shafts (Light Shafts quality and density), rain and snow with a slanted fall, wet surfaces, puddles and ripples (Wet Surfaces and Puddle Amount).
- A reworked night sky with varied stars, a faint Milky Way, a dimmer moon and cool moonlit clouds, and a calmer twilight with no colored bands at night.
- Distant shade for far terrain and a softer sun shadow edge that grows with distance (6 sample shadow softness at Balanced and above).
- Ambient occlusion: soft contact shading in creases, at block edges, under trees and leaves and in far terrain valleys, with a quality setting (off, standard, high) and a strength slider. It fades out smoothly with distance and never touches direct sun light.
- Entities and block entities now glow where they should (blaze, magma cube, fireballs, glow squid, end crystal, end portal, conduit), the beacon beam and end crystal beam are bright and see-through, enchantment glint pulses and block cracking is drawn again.
- Optional resource pack materials (labPBR): normal maps, shiny and metal highlights and emissive pixels, on by default at High and Ultra.
- First playable version of the Solane shader: terrain, entities, the hand, water, sky and Voxy distant terrain render in the Overworld, Nether and End with deferred lighting, exponential fog, a film-like tonemap and dithering.
- Shader settings screen with five presets (Low-end PC, Fast, Balanced, Quality, Ultra), a first set of lighting, fog, water and image options, and plain-language tooltips.
- New Block Light Shadows option (High and Ultra, prototype): interiors get darker between lamps, light pools around lamps with a gradient on walls, and corners get contact darkening.
- Adaptive exposure that follows the scene slowly, brightens dark nights and caves, and ignores single bright lights, with a fixed exposure mode that lifts dark nights slightly as the alternative.
- Optional temporal anti-aliasing and a cheap edge smoothing mode, both off by default.
- Optional film tonemap curve, cool shade grade and vibrance, plus a soft limit on very bright, very saturated colors such as cherry leaves.
- Real sun and moon shadows in the Overworld with soft edges, a smooth fade to sky light shading near the shadow distance so no hard edge or pop-in shows, and no shadows in the Nether and End.
- New Shadows settings screen: shadow map resolution, shadow distance, fade start, softness samples, entity shadows and block entity shadows; Low, Lean, High and Ultra presets set the map size and distance.
- Temporal anti-aliasing can now be switched on with one option; geometry is jittered and lighting is reconstructed without the jitter. The hand and distant terrain stay unjittered.
- With temporal anti-aliasing off, the soft shadow filter no longer shimmers from frame to frame.
- Colored block light in the Overworld: soul torches, lava, glowstone, sea lanterns, froglights, amethyst and other light blocks tint nearby surfaces with their own color, blocked by solid walls, with no visible edge where the effect ends.
- Held light sources now light nearby surfaces in their own color.
- New Colored Light settings screen: on or off, color strength, color reach and update speed; Low and Lean turn it off, High and Ultra update at full rate.
- Rain and snow lean along the cloud drift, fade with distance and are lit by the sky. Wet weather: ground and walls darken in rain, covered places stay dry, flat ground gets puddles that mirror the sky, and High adds rain rings and a wet shine. New Wet Weather and Puddle Amount options.

### Changed
- Sunlight is less harsh: a lower direct to ambient ratio, a slightly yellower sun, side shading and longer shadow range at High and Ultra.
- Every on or off option is now a 0 or 1 integer so Iris can show and save it in the settings menu (stars, entity shadows, film curve and others).
- The sky now has a proper blue gradient, a warm sunset glow, a sun disc, a moon that follows the moon phase, and stars at night.
- Night is much easier to see: open terrain gets a soft cool blue light that scales with the moon phase, and a new Night Brightness option adjusts it.
- Daytime light and shade are more natural: lit surfaces are clearly brighter than cool, slightly muted shade, and caves and roofs lose sky light.
- Distant terrain, including Voxy distant terrain, fades into a soft haze that starts about 40 blocks away; the Fog Density option controls it.
- Added Stars and Sun and Moon Size options.

### Fixed
- Heavily shaded areas such as tree canopies and trunks are no longer almost black; shade keeps a cool, readable level while caves stay dark.

### Perf
- Volume clouds are now drawn at half resolution in their own pass, which cuts their cost by about two thirds; a new Cloud Resolution setting (Full or Half) keeps the old full resolution path available.


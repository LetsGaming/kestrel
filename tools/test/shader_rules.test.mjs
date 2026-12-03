import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const shaders = path.resolve(import.meta.dirname, '..', '..', 'shaders');
const read = rel => fs.readFileSync(path.join(shaders, rel), 'utf8');

// Rules of single fixes that no capture shows at once. Each one names the issue it keeps fixed.

test('#17 the wet lens offset depends on the fade, never on the absolute time', () => {
  const finalPass = read('program/final.glsl');
  assert.doesNotMatch(finalPass, /frameTimeCounter/, 'an absolute time times a fade strobes after a long session');
  assert.match(finalPass, /q\.y \+= WL_SLIDE \* \(1\.0 - wl\);/);
});

test('#13 the TAA history is read at the pixel position, which the current jitter shifts back', () => {
  const taa = read('include/post/taa.glsl');
  assert.match(taa, /vec2 uvh = uvp \+ taa_jitter_px\(frameCounter\) \/ res;/);
  assert.doesNotMatch(taa, /taa_jitter_px\(frameCounter \+ 15\)/);
});

// The sun direction of the pack is (cos a, sin a, 0) with a = sunAngle * 2 pi (rising toward +x, elevation sin a), and the moon
// is its opposite. A star fixed to the sky must keep its lookup r while its world direction turns with a, so the lookup is the
// rotation of the view direction by -a. This is the same arithmetic as the shader line that the next test pins.
const starLookup = (d, a) => [d[0] * Math.cos(a) + d[1] * Math.sin(a), d[1] * Math.cos(a) - d[0] * Math.sin(a), d[2]];
const turn = (v, a) => [v[0] * Math.cos(a) - v[1] * Math.sin(a), v[0] * Math.sin(a) + v[1] * Math.cos(a), v[2]];

test('#10 a star fixed to the sky and the moon keep their lookup while the sky turns', () => {
  const star = [0.3, 0.7, 0.648074];
  const moonAtDawn = [-1, 0, 0];
  for (const a of [0.4, 1.3, 2.9, 4.4, 6.0]) {
    const lookStar = starLookup(turn(star, a), a);
    const lookMoon = starLookup(turn(moonAtDawn, a), a);
    star.forEach((x, i) => assert.ok(Math.abs(lookStar[i] - x) < 1e-9, `star axis ${i} at ${a}`));
    moonAtDawn.forEach((x, i) => assert.ok(Math.abs(lookMoon[i] - x) < 1e-9, `moon axis ${i} at ${a}`));
  }
});

test('#10 the star lookup rotates by minus the sky angle and the moon disc hides the stars', () => {
  const sky = read('include/sky/sky.glsl');
  assert.match(sky, /vec3 r = vec3\(d\.x \* ca \+ d\.y \* sa, d\.y \* ca - d\.x \* sa, d\.z\);/);
  assert.match(sky, /sky_stars\(d\) \* \(1\.0 - moon_cover\)/);
  assert.match(sky, /moon_cover = disc;/);
});

test('#15 the glint program adds its light to the forward colortex3 of the hand and leaves it alone elsewhere', () => {
  for (const dim of ['world0', 'world-1', 'world1']) {
    assert.match(read(`${dim}/gbuffers_armor_glint.fsh`), /\/\* DRAWBUFFERS:23 \*\//, `${dim} glint writes colortex2 and colortex3`);
  }
  const overlay = read('program/gbuffers_overlay.glsl');
  assert.match(overlay, /out vec4 out_c3;/);
  assert.match(overlay, /out_c3 = v_hand > 0\.5 \?/);
  const props = read('shaders.properties');
  assert.match(props, /^blend\.gbuffers_armor_glint\.colortex3 = ONE ONE ZERO ONE$/m);
});

test('#5 the range 0 ends the haze and the terrain fade at the render distance', () => {
  const fog = read('include/sky/fog.glsl');
  assert.match(fog, /float fog_range\(\) \{\s*return LOD_RANGE_HINT == 0 \? far : float\(LOD_RANGE_HINT\);/);
  assert.match(fog, /fog_scatter\(fog_range\(\), dir, fog_color_at\(dir\), lin\)/);
  assert.match(fog, /dist \/ fog_range\(\)/);
  assert.doesNotMatch(fog, /float\(LOD_RANGE_HINT\)\)/, 'the range is read through fog_range only');
  assert.match(read('settings.glsl'), /#define LOD_RANGE_HINT 2048 \/\/\[0 512 /);
  const lang = read('lang/en_us.lang');
  assert.match(lang, /^value\.LOD_RANGE_HINT\.0=/m);
});

test('#8 a glass or ice fragment clears the water marker where it covers water', () => {
  const translucent = read('program/gbuffers_translucent.glsl');
  assert.match(translucent, /#ifdef TRANS_SLOPE\n(?:  \/\/.*\n)*  out_slope = vec4\(0\.0, 0\.0, 0\.0, 1\.0\);/);
  assert.match(read('include/water/packed.glsl'), /glass and ice clear/i);
});

test('#9 the colored light fades to zero at the edge of its window on every axis, and the outer layers are cleared', () => {
  const field = read('include/lighting/lightfield.glsl');
  assert.match(field, /float lf_box_fade\(vec3 p\) \{[^}]*\/ vec3\(LF_HALF\)[^}]*\}/);
  assert.match(read('include/lighting/blocklight.glsl'), /float fade = \(1\.0 - t \* t \* \(3\.0 - 2\.0 \* t\)\) \* lf_box_fade\(p\);/);
  assert.match(read('program/shadowcomp_light.glsl'), /w\.y == 0 \|\| w\.y == LF_SIZE\.y - 1/);
});

test('#16 the lines program has its blend state set in both states of Litematica Support', () => {
  const props = read('shaders.properties');
  assert.match(props, /#if LITEMATICA_FIX\nblend\.gbuffers_basic = ONE ONE_MINUS_SRC_ALPHA ONE ONE_MINUS_SRC_ALPHA\n#else\nblend\.gbuffers_basic = off\n#endif/);
});

test('#23 rain only reduces a color boost and does not undo a choice for less color', () => {
  assert.match(read('include/color.glsl'), /float sat = 1\.0 \+ \(GRADE_SATURATION - 1\.0\) \* \(GRADE_SATURATION > 1\.0 \? boost_scale : 1\.0\);/);
});

test('#22 the AO radius cap follows the screen height and the respawn anchor lights only when charged', () => {
  assert.match(read('include/lighting/ao.glsl'), /#define AO_REF_HEIGHT 1440\.0/);
  assert.match(read('program/deferred_ao.glsl'), /AO_MAX_PIXELS \* viewHeight \/ AO_REF_HEIGHT\)/);
  const anchor = read('block.properties').match(/^block\.28 = (.+)$/m)[1].trim().split(/\s+/);
  assert.deepEqual(anchor, [1, 2, 3, 4].map(n => `minecraft:respawn_anchor:charges=${n}`));
});

test('#23 only up facing water writes the water marker that the screen reflection reads', () => {
  assert.match(read('program/gbuffers_translucent.glsl'), /out_slope = n\.y > 0\.9 \? water_pack\(sl, sky_w\) : vec4\(0\.0, 0\.0, 0\.0, 1\.0\);/);
});

test('#23 the drifting snow and sand blend the two time bases at the wrap of frameTimeCounter', () => {
  const drift = read('include/drift.glsl');
  assert.match(drift, /float k = smoothstep\(0\.0, DRIFT_WRAP_FADE, t\);/);
  assert.match(drift, /wrap_weight\(k, i\) \* drift_streamers\(xz, wrap_time\(t, i\), footprint, shaded\)/);
  assert.match(drift, /drift_streamers_wrapped\(texel, frameTimeCounter, footprint, snow\)/);
});

test('#12 the option that could not lift the clouds above the player is gone', () => {
  for (const file of ['settings.glsl', 'lang/en_us.lang', 'shaders.properties', 'include/sky/clouds/weather.glsl']) {
    assert.doesNotMatch(read(file), /CLOUDS_LIFT_TALL/, file);
  }
});

test('#34 the shadow filter rotates a constant tap table with one sine and cosine, and the table is the golden angle spiral', () => {
  const shadow = read('include/lighting/shadow.glsl');
  assert.doesNotMatch(shadow, /vec2\(cos\(a\), sin\(a\)\)/);
  assert.match(shadow, /vec2 rot_cs = vec2\(cos\(rot\), sin\(rot\)\);/);
  const table = [...shadow.match(/const vec2 SHADOW_TAP_DIR\[6\] = vec2\[6\]\(([^;]+)\);/)[1].matchAll(/vec2\(([-\d.]+), ([-\d.]+)\)/g)];
  assert.equal(table.length, 6);
  table.forEach((m, i) => {
    const a = i * 2.39996323;
    assert.ok(Math.abs(Number(m[1]) - Math.cos(a)) < 2e-6 && Math.abs(Number(m[2]) - Math.sin(a)) < 2e-6, `tap ${i}`);
  });
  assert.match(shadow, /#define SHADOW_FILTER_TAPS 6[^]*#define SHADOW_FILTER_TAPS 4/);
});

test('#35 the cloud shadow map pass and its readers share one gate, so the map is not marched when no reader fetches it', () => {
  const shadow = read('include/sky/clouds/shadow.glsl');
  assert.match(shadow, /float cloud_shadow_gate\(\) \{\n  return smoothstep\(CS_SUN_A, CS_SUN_B, sun_dir_world\(\)\.y\) \* \(1\.0 - cloud_state\(\)\.rain\);\n\}/);
  assert.match(shadow, /float k = cloud_shadow_gate\(\);/);
  assert.match(read('program/prepare_cloudmap.glsl'), /if \(cloud_shadow_gate\(\) <= 0\.0\) \{\n    out_map = vec4\(0\.0\);\n    return;\n  \}/);
});

// A bilinear fetch in one dimension at texel space coordinate x (texel n has its center at n + 0.5), with clamp to edge.
const bilinear = (t, x) => {
  const p = x - 0.5, n = Math.floor(p), f = p - n;
  const at = i => t[Math.min(Math.max(i, 0), t.length - 1)];
  return at(n) * (1 - f) + at(n + 1) * f;
};

test('#30 two bilinear taps per axis give the 3 tap tent of bilinear taps one texel apart', () => {
  const t = [0.3, 1.7, 0.2, 4.0, 0.9, 2.2, 0.0, 3.1];
  for (const x of [0.5, 1.3, 2.9, 3.5, 4.123, 6.7, 7.5]) {
    const tent = 0.25 * bilinear(t, x - 1) + 0.5 * bilinear(t, x) + 0.25 * bilinear(t, x + 1);
    const f = (x - 0.5) - Math.floor(x - 0.5);
    const m = Math.floor(x - 0.5);
    const wa = (3 - 2 * f) / 4, wb = (1 + 2 * f) / 4;
    const two = wa * bilinear(t, m - 0.5 + (2 - f) / (3 - 2 * f)) + wb * bilinear(t, m + 1.5 + f / (1 + 2 * f));
    assert.ok(Math.abs(tent - two) < 1e-9, `x ${x}: ${tent} against ${two}`);
  }
});

test('#30 bloom_up reads four bilinear taps with those positions and weights', () => {
  const bloom = read('include/post/bloom.glsl');
  const body = bloom.match(/vec3 bloom_up\(sampler2D lvl, vec2 uv\) \{[^]*?\n\}/)[0];
  assert.equal((body.match(/texture\(lvl,/g) ?? []).length, 4);
  assert.match(body, /vec2 wa = \(3\.0 - 2\.0 \* f\) \* 0\.25;/);
  assert.match(body, /vec2 wb = \(1\.0 \+ 2\.0 \* f\) \* 0\.25;/);
  assert.match(body, /vec2 pa = \(m - 0\.5 \+ \(2\.0 - f\) \/ \(3\.0 - 2\.0 \* f\)\) \/ size;/);
  assert.match(body, /vec2 pb = \(m \+ 1\.5 \+ f \/ \(1\.0 \+ 2\.0 \* f\)\) \/ size;/);
});

// JavaScript twin of fog_airmass: the integral of a density that is 1 below startY and falls off exponentially above it.
const airmass = (y0, dy, d, startY, h) => {
  const a = Math.max(y0 - startY, 0) / h, k = dy / h;
  let dfloor = d;
  if (dy < 0) dfloor = a > 0 ? Math.min(d, (a * h) / -dy) : 0;
  const dbelow = dy > 0 && y0 < startY ? Math.min(d, (startY - y0) / dy) : 0;
  const de = dfloor - dbelow;
  const x = k * de;
  const ex = Math.abs(x) < 0.001 ? de : (1 - Math.exp(-x)) / k;
  return Math.exp(-a) * ex + (d - dfloor) + dbelow;
};
const airmassByStepping = (y0, dy, d, startY, h, n = 200000) => {
  let sum = 0;
  for (let i = 0; i < n; i++) {
    const t = ((i + 0.5) / n) * d, y = y0 + dy * t;
    sum += (y < startY ? 1 : Math.exp(-(y - startY) / h)) * (d / n);
  }
  return sum;
};

test('#23 the haze air mass counts the part of the ray below the start height for a camera below it looking up', () => {
  for (const [y0, dy, d] of [[30, 0.3, 400], [10, 0.1, 600], [62, 0.2, 300], [100, -0.2, 700], [100, 0.4, 500], [40, -0.5, 200], [40, 0.02, 3000]]) {
    for (const h of [150, 40]) {
      const exact = airmassByStepping(y0, dy, d, 62, h), formula = airmass(y0, dy, d, 62, h);
      assert.ok(Math.abs(exact - formula) < 1e-3 * Math.max(exact, 1), `y0 ${y0} dy ${dy} d ${d} h ${h}: ${formula} against ${exact}`);
    }
  }
  const fog = read('include/sky/fog.glsl');
  assert.match(fog, /float dbelow = \(dy > 0\.0 && y0 < start_y\) \? min\(d, \(start_y - y0\) \/ dy\) : 0\.0;/);
  assert.match(fog, /return exp\(-a\) \* ex \+ \(d - dfloor\) \+ dbelow;/);
});

test('#18 the wave fade ends before the loaded chunks do at a small render distance and is unchanged from 9 chunks up', () => {
  const sky = read('include/sky/skymap.glsl');
  assert.match(sky, /return far_fade\(dist, min\(40\.0, 0\.35 \* far\), min\(110\.0, 0\.8 \* far\)\);/);
  const range = far => [Math.min(40, 0.35 * far), Math.min(110, 0.8 * far)];
  assert.deepEqual(range(192), [40, 110]);
  assert.deepEqual(range(144), [40, 110]);
  assert.ok(range(80)[1] < 80 && range(80)[0] < range(80)[1], 'five chunks');
});

test('#22 the held light is placed with relativeEyePosition, which the camera position shift of Iris does not break', () => {
  const light = read('include/lighting/blocklight.glsl');
  assert.match(light, /vec3 lp = vec3\(0\.0, -0\.45, 0\.0\) - relativeEyePosition;/);
  assert.doesNotMatch(light, /eyePosition - cameraPosition/);
});

// JavaScript twin of the opaque test of lf_voxelize. A face is its corners relative to the block center and the half size of its
// texture area. The result is the number of corners that store the opaque code.
const opaqueStores = (corners, normal, half) => corners.filter(d => {
  const tang = normal.map(n => (Math.abs(n) >= 0.5 ? 0 : 1));
  const outward = d[0] * normal[0] + d[1] * normal[1] + d[2] * normal[2];
  return outward > 0.45 && d.every((v, i) => v * tang[i] - (1 - tang[i]) < -0.45) && Math.min(...half) >= 0.8 * Math.max(...half);
}).length;
const side = (x0, x1, y0, y1) => [[x0, y0, 0.5], [x1, y0, 0.5], [x0, y1, 0.5], [x1, y1, 0.5]];
const top = (r, y) => [[-r, y, -r], [r, y, -r], [-r, y, r], [r, y, r]];

test('#22 only a full cube face stores the opaque voxel code, once', () => {
  assert.equal(opaqueStores(side(-0.5, 0.5, -0.5, 0.5), [0, 0, 1], [8, 8]), 1, 'full side');
  assert.equal(opaqueStores(top(0.5, 0.5), [0, 1, 0], [8, 8]), 1, 'full top');
  assert.equal(opaqueStores(side(-0.5, 0.5, -0.5, 0.4375), [0, 0, 1], [8, 7.5]), 1, 'side of a dirt path');
  assert.equal(opaqueStores(side(-0.5, 0.5, -0.5, 0), [0, 0, 1], [8, 4]), 0, 'bottom slab side');
  assert.equal(opaqueStores(side(-0.5, 0.5, 0, 0.5), [0, 0, 1], [8, 4]), 0, 'top slab side');
  assert.equal(opaqueStores(top(0.125, 0.5), [0, 1, 0], [2, 2]), 0, 'fence post top');
  const shadow = read('program/shadow.glsl');
  assert.match(shadow, /vec3 center = rel \+ m;/);
  assert.match(shadow, /all\(lessThan\(d \* tang - \(vec3\(1\.0\) - tang\), vec3\(-0\.45\)\)\)/);
  assert.match(shadow, /#define LF_FACE_MIN_ASPECT 0\.8/);
});

test('#22 conduits and ender chests reach the voxel image as block entities and cast no new shadow', () => {
  assert.match(read('shaders.properties'), /#if COLORED_LIGHT_ENABLE == 1\nshadowLightBlockEntities = true\n#endif/);
  const shadow = read('program/shadow.glsl');
  assert.match(shadow, /if \(blockEntityId == BLOCK_ID_CONDUIT \|\| blockEntityId == BLOCK_ID_ENDER_CHEST\)/);
  assert.match(shadow, /#if defined\(LF_ACTIVE\) && SHADOW_BLOCK_ENTITIES == 0[^#]*if \(blockEntityId > 1\) \{\n    gl_Position = vec4\(2\.0, 2\.0, 2\.0, 1\.0\);/);
});

// JavaScript twin of the fade of a vanished emitter at half rate (one update every second frame), in image levels.
const heldAfter = (fps, seconds) => {
  let level = 255;
  for (let frame = 0; frame < seconds * fps; frame += 2) level -= Math.floor(120 / fps + ((frame % 1024) * 0.61803398875) % 1);
  return level;
};

test('#22 a removed light fades in the same time at every frame rate', () => {
  const at60 = heldAfter(60, 2);
  assert.equal(at60, 255 - 120, 'two levels per update at 60 fps');
  for (const fps of [30, 90, 144, 240, 500]) assert.ok(Math.abs(heldAfter(fps, 2) - at60) <= 6, `${fps} fps: ${heldAfter(fps, 2)}`);
  const shadowcomp = read('program/shadowcomp_light.glsl');
  assert.match(shadowcomp, /#define LF_HOLD_RATE 120\.0/);
  assert.match(shadowcomp, /floor\(LF_HOLD_RATE \* frameTime \+ fract\(float\(frameCounter % 1024\) \* 0\.61803398875\)\) \/ 255\.0;/);
});

test('#22 the world border is drawn forward, because its program runs after the lighting pass', () => {
  for (const dim of ['world0', 'world-1', 'world1']) {
    assert.match(read(`${dim}/gbuffers_textured.fsh`), /\/\* DRAWBUFFERS:3 \*\/\n#include "\/program\/gbuffers_border\.glsl"/, dim);
    assert.match(read(`${dim}/gbuffers_textured.vsh`), /gbuffers_border\.glsl/, dim);
  }
  assert.match(read('shaders.properties'), /^blend\.gbuffers_textured = ONE ONE ZERO ONE$/m);
});

test('#23 each bloom level is read where its texels were taken from, at every view size', () => {
  // A texel of a level covers texelPx screen pixels, and bloom_up reads the level at uv times its size.
  const levelTexel = (screenPx, texelPx, levelSize) => (screenPx / (texelPx * levelSize)) * levelSize;
  for (const view of [1080, 1440, 2160, 720, 1017]) {
    let size = view;
    for (const [ratio, texelPx] of [[2, 2], [4, 8], [4, 32]]) {
      size = Math.floor(size / ratio);
      const centre = 3.5 * texelPx;
      assert.ok(Math.abs(levelTexel(centre, texelPx, size) - 3.5) < 1e-9, `${view} ${texelPx}`);
    }
  }
  const bloom = read('include/post/bloom.glsl');
  assert.match(bloom, /return bloom_up\(lvl, screen_px \/ \(texel_px \* vec2\(textureSize\(lvl, 0\)\)\)\);/);
  for (const [tex, px] of [[6, 2], [7, 8], [8, 32]]) assert.ok(bloom.includes(`bloom_level(colortex${tex}, screen_px, ${px}.0)`), `colortex${tex}`);
});

test('#23 with TAA the picture is dithered after the history, at the 8 bit output', () => {
  const finalPass = read('program/final.glsl');
  assert.match(finalPass, /#if TAA_ENABLED\n(?:  \/\/.*\n)*  shown \+= dither_tpdf\(px, frameCounter\) \/ 255\.0;\n#endif\n  out_screen/);
});

test('#23 the ember field is the same on both sides of its wrap', () => {
  const nether = read('include/post/nether.glsl');
  const period = Number(nether.match(/#define EMBER_PERIOD (\d+)\.0/)[1]);
  const sizes = [...nether.matchAll(/ember_layer\(ro, dir, scene_dist, ([\d.]+),/g)].map(m => Number(m[1]));
  assert.equal(sizes.length, 2);
  for (const size of sizes) assert.ok(Number.isInteger(period / size), `${size} block cubes`);
  assert.equal(30000 % period, 0, 'the camera position shift of Iris');
  assert.match(nether, /vec3 ro = mod\(cameraPosition, EMBER_PERIOD\);/);
  assert.match(nether, /vec3 key = mod\(cell \+ 0\.5, cells\);/);
  assert.doesNotMatch(nether, /ember_hash\(cell,/);
});

test('#23 the cloud detail fade follows the pixel size and is unchanged at 1440p with a field of view of 70', () => {
  const config = read('include/sky/clouds/config.glsl');
  const proj = Number(config.match(/const float CLOUD_REF_PROJ = ([\d.]+);/)[1]);
  assert.ok(Math.abs(proj - 1 / Math.tan((35 * Math.PI) / 180)) < 1e-5);
  assert.match(config, /const float CLOUD_REF_HEIGHT = 1440\.0;/);
  const march = read('include/sky/clouds/march.glsl');
  assert.match(march, /float pixel_angle = CLOUD_PIXEL_ANGLE \* \(CLOUD_REF_HEIGHT \/ viewHeight\) \* \(CLOUD_REF_PROJ \/ gbufferProjection\[1\]\[1\]\);/);
  assert.match(march, /float fp = max\(tt \* pixel_angle, 0\.35 \* ds\);/);
});

test('#23 the rain style leaves snow alone: white texels are snow, the blue vanilla rain texels are not', () => {
  const snowTexel = ([r, , b, a]) => a > 0 && b - r < 0.15 * b;
  assert.ok(snowTexel([1, 1, 1, 1]), 'vanilla snow is pure white');
  // Darkest and lightest opaque texel of the vanilla rain texture, and a transparent texel of both textures.
  for (const rain of [[47, 80, 166, 14], [96, 129, 204, 255]]) assert.ok(!snowTexel(rain.map(v => v / 255)), String(rain));
  assert.ok(!snowTexel([0, 0, 0, 0]));
  const weather = read('program/gbuffers_weather.glsl');
  assert.match(weather, /return c\.a > 0\.0 && c\.b - c\.r < 0\.15 \* c\.b;/);
  assert.match(weather, /if \(snow\) \{\n    tex = plain;\n  \} else if \(snow_texel\(tex\)\) \{\n    tex\.a = 0\.0;/);
  assert.match(weather, /float thin = snow \? 0\.0 : /);
});

test('#23 the TAA camera motion is built from whole blocks and fractions, which stay exact far from the origin', () => {
  const prev = 29999.7, now = 29999.7123;
  const f = Math.fround;
  const floatDelta = f(f(now) - f(prev));
  const splitDelta = f(f(Math.floor(now) - Math.floor(prev)) + f(f(now - Math.floor(now)) - f(prev - Math.floor(prev))));
  assert.ok(Math.abs(floatDelta - 0.0123) > 1e-3, 'a float position loses the motion');
  assert.ok(Math.abs(splitDelta - 0.0123) < 1e-6);
  assert.match(read('include/post/taa.glsl'), /prev_rel = rel \+ \(vec3\(cameraPositionInt - previousCameraPositionInt\) \+ \(cameraPositionFract - previousCameraPositionFract\)\);/);
});

test('#35 the voxel write of the shadow vertex stage tests the block id before the position work', () => {
  const body = read('program/shadow.glsl').match(/void lf_voxelize\(vec3 rel\) \{[^]*?\n\}/)[0];
  assert.match(body, /#ifndef LF_SOLID_WRITE\n  if \(!emitter\) \{\n    return;/);
  assert.ok(body.indexOf('if (!emitter)') < body.indexOf('at_midBlock.xyz'));
  assert.ok(body.indexOf('if (code != 0u)') < body.indexOf('vec3 center = rel + m;'));
});

test('#35 water stays out of the shadow map, which no program reads where the translucent draw can change it', () => {
  const files = fs.readdirSync(shaders, { recursive: true }).filter(f => /\.(glsl|vsh|fsh|csh|gsh|json)$/.test(f));
  assert.ok(files.length > 100);
  for (const f of files) {
    assert.doesNotMatch(read(f), /uniform\s+\w*sampler\w*\s+(shadowtex0|shadowcolor\w*|shadow|watershadow)\b/, f);
  }
  assert.match(read('world0/shadow.vsh'), /#define SHADOW_WATER_CLIP/);
  for (const f of ['world0/shadow_solid.vsh', 'world0/shadow_cutout.vsh']) assert.doesNotMatch(read(f), /SHADOW_WATER_CLIP/, f);
  assert.match(read('program/shadow.glsl'), /if \(int\(mc_Entity\.x \+ 0\.5\) == BLOCK_ID_WATER\) \{\n    gl_Position = vec4\(2\.0, 2\.0, 2\.0, 1\.0\);/);
  assert.ok(!fs.existsSync(path.join(shaders, 'world0', 'shadow_water.vsh')), 'a shadow_water program would take the translucent terrain');
});

test('#35 composite5 draws into the history only with TAA, and covers one pixel for the exposure state alone', () => {
  for (const dim of ['world0', 'world-1', 'world1']) {
    assert.match(read(`${dim}/composite5.fsh`), /composite_taa\.glsl"\r?\n#if TAA_ENABLED\r?\n\/\* DRAWBUFFERS:53 \*\/\r?\n#else\r?\n\/\* DRAWBUFFERS:3 \*\/\r?\n#endif/, dim);
  }
  const pass = read('program/composite_taa.glsl');
  assert.match(pass, /#if TAA_ENABLED \|\| AA_FXAA\r?\n#include "\/program\/fullscreen\.glsl"/);
  assert.match(pass, /gl_Position = vec4\(s \* 2\.0 \/ vec2\(viewWidth, viewHeight\) - 1\.0, 0\.0, 1\.0\);/);
  // The quad spans pixel 0 to 1 on each axis, so it holds the center of the first pixel and of no other.
  for (const view of [1080, 1440, 2160, 1017]) {
    const hi = ((2 / view - 1) * 0.5 + 0.5) * view;
    assert.ok(hi > 0.5 && hi < 1.5, `${view}: ${hi}`);
  }
});

test('#35 colortex11 is written in the Overworld only, where its readers are compiled', () => {
  for (const dim of ['world-1', 'world1']) {
    for (const f of fs.readdirSync(path.join(shaders, dim)).filter(n => n.endsWith('.fsh'))) {
      const targets = read(`${dim}/${f}`).match(/\/\* RENDERTARGETS: ([\d,]+) \*\//);
      assert.ok(!targets || !targets[1].split(',').includes('11'), `${dim}/${f}`);
    }
  }
  assert.match(read('include/water/refract.glsl'), /#if DIMENSION == 0 && WATER_QUALITY >= 1\r?\n#define REFRACT_ACTIVE 1/);
  assert.match(read('program/composite_bloom.glsl'), /#if BLOOM_PASS == 1 && DIMENSION == 0 && WATER_QUALITY >= 1\r?\nuniform sampler2D colortex11;/);
  assert.match(read('program/deferred_lighting.glsl'), /#if DIMENSION == 0\r?\n(?:\/\/.*\r?\n)*uniform sampler2D colortex11;/);
});

test('#35 the sky direction map leaves the stars out without adding and subtracting them', () => {
  const map = read('program/deferred_skymap.glsl');
  assert.doesNotMatch(map, /sun_disk\(/);
  assert.match(map, /if \(moon_cover > 0\.0\) \{\r?\n    disk -= sky_stars\(dir\) \* moon_cover;/);
  // The old line was max(light + stars * (1 - cover) - stars, 0).
  for (const [light, stars, cover] of [[0.2, 0.7, 0], [1.4, 0.3, 0.5], [0.05, 0.9, 1], [14, 0, 0]]) {
    const old = Math.max(light + stars * (1 - cover) - stars, 0);
    const now = Math.max(cover > 0 ? light - stars * cover : light, 0);
    assert.ok(Math.abs(old - now) < 1e-12, `${light} ${stars} ${cover}`);
  }
});

test('clouds in front of terrain start at the real base of the layer, never at the hanging bottoms', () => {
  const read = file => fs.readFileSync(path.join(import.meta.dirname, '..', '..', 'shaders', file), 'utf8');
  const lighting = read('program/deferred_lighting.glsl');
  const over = lighting.slice(lighting.indexOf('vec3 cloud_over_terrain'), lighting.indexOf('layout(location = 0) out vec4 out_color'));
  assert.match(over, /cloud_terrain_span\(dir, start, stop\)/);
  assert.doesNotMatch(over, /CLOUD_BASE_DROP/);
  assert.match(read('include/sky/clouds/texel.glsl'), /cloud_terrain_span\(ray\.dir, start, stop\)/);
});

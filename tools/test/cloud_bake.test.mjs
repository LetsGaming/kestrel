import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

// Window and addressing maths of the baked weather map (shaders/include/sky/clouds/bake.glsl, dev switch).

const shaders = path.resolve(import.meta.dirname, '..', '..', 'shaders');
const read = rel => fs.readFileSync(path.join(shaders, rel), 'utf8');
const bake = read('include/sky/clouds/bake.glsl');
const config = read('include/sky/clouds/config.glsl');
const shadow = read('include/sky/clouds/shadow.glsl');
const march = read('include/sky/clouds/march.glsl');
const weather = read('include/sky/clouds/weather.glsl');
const program = read('program/begin_weather.glsl');
const properties = read('shaders.properties');

// The lines that the preprocessor keeps for the given macro values. Enough for #if, #else and #endif on integers.
function active(text, values) {
  const stack = [];
  const out = [];
  const holds = expr => {
    const js = expr.replace(/defined\s*\(?\s*\w+\s*\)?/g, '0').replace(/[A-Za-z_]\w*/g, name => String(values[name] ?? 0));
    return Boolean(Function(`return (${js});`)());
  };
  for (const line of text.split(/\r?\n/)) {
    const m = line.match(/^\s*#\s*(if|ifdef|ifndef|else|elif|endif)\b(.*)$/);
    const on = stack.every(s => s.on);
    if (!m) {
      if (on) out.push(line);
    } else if (m[1] === 'if') {
      const v = holds(m[2]);
      stack.push({ on: v, taken: v });
    } else if (m[1] === 'ifdef' || m[1] === 'ifndef') {
      const v = (m[2].trim() in values) === (m[1] === 'ifdef');
      stack.push({ on: v, taken: v });
    } else if (m[1] === 'elif') {
      const top = stack.at(-1);
      top.on = !top.taken && holds(m[2]);
      top.taken ||= top.on;
    } else if (m[1] === 'else') {
      const top = stack.at(-1);
      top.on = !top.taken;
      top.taken = true;
    } else {
      stack.pop();
    }
  }
  return out.join('\n');
}

const number = (text, re) => {
  const m = text.match(re);
  assert.ok(m, `pattern ${re} not found`);
  return Number(m[1]);
};

const TILE = number(bake, /const int CLOUD_BAKE_TILE = (\d+);/);
const REFRESH = number(bake, /const float CLOUD_BAKE_REFRESH = ([\d.]+);/);
const TEXELS = [4, 8];
const QUALITIES = [0, 1, 2, 3];

function window_(quality, texel) {
  const blocks = number(active(bake, { CLOUD_QUALITY: quality }), /#define CLOUD_BAKE_BLOCKS (\d+)/);
  const size = blocks / texel;
  const tiles = size / TILE;
  assert.ok(Number.isInteger(size) && Number.isInteger(tiles) && tiles % 2 === 0, `window ${blocks} at texel ${texel}`);
  return { texel, size, tiles, half: ((tiles / 2 - 1) * TILE - 1) * texel };
}

// Largest horizontal distance (per axis) from the camera at which a reader of the weather map samples it.
function reach(quality) {
  const lean = number(read('include/sky/clouds/density.glsl'), /CLOUD_WIND_DIR \* \(([\d.]+) \* hs\)/);
  const thickness = number(weather, /mix\(([\d.]+), 200\.0, cs\.rain\)/) + number(config, /CLOUD_STORM_THICK = ([\d.]+)/);
  const csmWidth = number(shadow, /CSM_WIDTH = ([\d.]+)/);
  const csmSize = number(shadow, /CSM_SIZE = ([\d.]+)/);
  const plane = number(shadow, /CSM_PLANE = ([\d.]+)/);
  const shadowMap = csmWidth / 2 + csmWidth / csmSize + lean * plane * thickness;
  let view;
  if (quality === 0) {
    view = number(march, /if \(t > ([\d.]+)\)/) + number(march, /hit \+ lxz \* (70\.0)/);
  } else {
    const range = number(active(config, { CLOUD_QUALITY: quality }), /CLOUD_RANGE_END = ([\d.]+)/);
    const lightTap = number(march, /float lp_len = clamp\([^;]*, [\d.]+, ([\d.]+)\);/);
    view = range + lightTap + lean * thickness;
  }
  return Math.max(view, shadowMap);
}

test('the window covers every distance the clouds and the cloud shadow map sample', () => {
  for (const quality of QUALITIES) {
    for (const texel of TEXELS) {
      const w = window_(quality, texel);
      assert.ok(w.half >= reach(quality), `quality ${quality}, texel ${texel}: half ${w.half} < reach ${reach(quality)}`);
    }
  }
});

test('the two dev defines of shaders.properties repeat settings.glsl', () => {
  const settings = read('settings.glsl');
  for (const name of ['CLOUD_WEATHER_BAKE', 'CLOUD_WEATHER_TEXEL']) {
    const re = new RegExp(String.raw`^#define ${name} (\d+)$`, 'm');
    assert.equal(number(properties, re), number(settings, re), name);
  }
});

test('image sizes and work groups match the window of each tier and texel width', () => {
  const body = properties.replace(/^#define CLOUD_WEATHER_\w+ \d+$/gm, '');
  for (const quality of QUALITIES) {
    for (const texel of TEXELS) {
      const values = { CLOUD_WEATHER_BAKE: 1, CLOUD_WEATHER_TEXEL: texel, CLOUD_QUALITY: quality, CLOUDS_AMOUNT: 2 };
      const w = window_(quality, texel);
      // shaders.properties uses # for comments too, so only its conditional block is evaluated.
      const block = body.slice(body.indexOf('#if CLOUD_WEATHER_BAKE'), body.indexOf('program.world0/begin.enabled'));
      const lines = active(block + '\n#endif', values);
      const sizes = name => [...lines.matchAll(new RegExp(String.raw`^image\.${name} = .* (\d+) (\d+)$`, 'gm'))].map(m => [+m[1], +m[2]]);
      assert.deepEqual(sizes('cloudwxfine'), [[w.size + 1, w.size + 1]]);
      assert.deepEqual(sizes('cloudwxcoarse'), [[w.size + 1, w.size + 1]]);
      assert.deepEqual(sizes('cloudwxtag'), [[w.tiles, w.tiles]]);
      const groups = [...active(program, values).matchAll(/const ivec3 workGroups = ivec3\((\d+), (\d+), 1\);/g)].map(m => [+m[1], +m[2]]);
      assert.deepEqual(groups, [[w.tiles, w.tiles]]);
    }
  }
});

// JavaScript copies of the shader addressing. The next test pins the shader lines they copy.
const mod = (x, n) => x - n * Math.floor(x / n);
const origin = (camP, w) => Math.floor(camP / (TILE * w.texel)) - w.tiles / 2;
const worldTile = (st, first, w) => st - w.tiles * Math.floor((st - first + 0.5) / w.tiles);
const readerTexel = (p, w) => mod(p * (1 / w.texel) - 0.5, w.size);

test('the shader holds the addressing that is tested here', () => {
  assert.match(bake, /return ivec2\(floor\(p \/ \(float\(CLOUD_BAKE_TILE\) \* CLOUD_BAKE_TEXEL\)\)\) - CLOUD_BAKE_TILES \/ 2;/);
  assert.match(bake, /return st - CLOUD_BAKE_TILES \* ivec2\(floor\(\(vec2\(st - origin\) \+ 0\.5\) \/ float\(CLOUD_BAKE_TILES\)\)\);/);
  assert.match(bake, /vec2 g = mod\(p \* \(1\.0 \/ CLOUD_BAKE_TEXEL\) - 0\.5, float\(CLOUD_BAKE_SIZE\)\);/);
  assert.match(bake, /return \(g \+ 0\.5\) \/ float\(CLOUD_BAKE_SIZE \+ 1\);/);
  assert.match(bake, /CLOUD_BAKE_HALF = float\(\(CLOUD_BAKE_TILES \/ 2 - 1\) \* CLOUD_BAKE_TILE - 1\) \* CLOUD_BAKE_TEXEL;/);
  assert.match(program, /vec2 p = \(vec2\(world \* CLOUD_BAKE_TILE \+ local\) \+ 0\.5\) \* CLOUD_BAKE_TEXEL;/);
});

test('the wrap fade reads the live map, because its callers pass a time base that the images do not hold', () => {
  assert.match(weather, /if \(frameTimeCounter >= CLOUD_WRAP_FADE && cloud_bake_covers\(xz\)\) \{/);
});

test('each storage tile holds one world tile of the window', () => {
  const w = window_(1, 8);
  for (const first of [0, 1, -1, 127, 128, -129, 500000, -500001]) {
    const seen = new Set();
    for (let st = 0; st < w.tiles; st++) {
      const world = worldTile(st, first, w);
      assert.ok(world >= first && world < first + w.tiles, `origin ${first}, tile ${st}: ${world}`);
      assert.equal(mod(world, w.tiles), st);
      seen.add(world);
    }
    assert.equal(seen.size, w.tiles);
  }
});

test('inside the covered distance both bilinear texels hold the world texels around the sample', () => {
  let seed = 11;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (const quality of [1, 3]) {
    for (const texel of TEXELS) {
      const w = window_(quality, texel);
      // Image coordinate c holds storage texel c mod size: row size repeats row 0.
      const held = (c, first) => {
        const s = mod(c, w.size);
        return worldTile(Math.floor(s / TILE), first, w) * TILE + (s % TILE);
      };
      for (let i = 0; i < 4000; i++) {
        const camP = (rnd() - 0.5) * (i % 2 ? 60000 : 2000);
        const edge = i % 4 === 0 ? -1 : i % 4 === 1 ? 1 : 2 * rnd() - 1;
        const p = camP + edge * w.half * 0.999999;
        const first = origin(camP, w);
        const g = readerTexel(p, w);
        const c0 = Math.floor(g);
        const world0 = Math.floor(p / w.texel - 0.5);
        assert.ok(c0 >= 0 && c0 + 1 <= w.size, `image coordinate ${c0}`);
        assert.equal(held(c0, first), world0);
        assert.equal(held(c0 + 1, first), world0 + 1);
        assert.ok(Math.abs(g - c0 - (p / w.texel - 0.5 - world0)) < 1e-6);
      }
    }
  }
});

test('the refresh keeps every tile less than one period old', () => {
  const phase = (x, y) => {
    const d = x * 0.7548776662 + y * 0.5698402910;
    return d - Math.floor(d);
  };
  assert.match(bake, /return floor\(t \/ CLOUD_BAKE_REFRESH \+ fract\(dot\(vec2\(st\), vec2\(0\.7548776662, 0\.5698402910\)\)\)\);/);
  for (const [x, y] of [[0, 0], [5, 90], [127, 127]]) {
    const epoch = t => Math.floor(t / REFRESH + phase(x, y));
    let baked = 0;
    let count = 0;
    for (let t = 0; t < 100; t += 1 / 60) {
      if (epoch(t) !== epoch(baked)) {
        baked = t;
        count++;
      }
      assert.ok(t - baked < REFRESH);
    }
    assert.ok(count >= 100 / REFRESH - 1 && count <= 100 / REFRESH + 1, `${count} refreshes`);
  }
});

test('the encoded sum range holds every value of the coverage sum', () => {
  const weights = config.match(/CLOUD_COV_W = vec4\(([^)]*)\)/)[1].split(',').map(Number);
  const scatter = number(config, /CLOUD_SCATTER = ([\d.]+)/);
  const [, offset, scale] = bake.match(/return \(s \+ ([\d.]+)\) \/ ([\d.]+);/).map(Number);
  const lo = -0.5 * scatter;
  const hi = weights.reduce((a, b) => a + b, 0) + 0.5 * scatter;
  assert.ok(lo >= -offset && hi <= scale - offset, `range ${lo} to ${hi}`);
  assert.match(bake, new RegExp(String.raw`return v \* ${scale} - ${offset};`));
});

import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

// Scheduling and reprojection maths of the cloud dev switches CLOUD_DEV_REPROJECT and CLOUD_DEV_AMORTIZE. The functions
// below are copies of the shader arithmetic; the "holds" tests pin the shader lines they copy.

const shaders = path.resolve(import.meta.dirname, '..', '..', 'shaders');
const read = rel => fs.readFileSync(path.join(shaders, rel), 'utf8').replace(/\r\n/g, '\n');
const schedule = read('include/sky/clouds/schedule.glsl');
const temporal = read('include/sky/clouds/temporal.glsl');
const density = read('include/sky/clouds/density.glsl');
const wind = read('include/sky/cloud_wind.glsl');
const thin = read('include/sky/clouds/thin.glsl');
const march = read('program/deferred_clouds_march.glsl');
const properties = read('shaders.properties');
const settings = read('settings.glsl');

// Iris wraps frameCounter here.
const FRAME_WRAP = 720720;

const phaseOffset = frame => {
  const p = frame % 4;
  return [p === 1 || p === 2 ? 1 : 0, p === 1 || p === 3 ? 1 : 0];
};
const blockCount = size => size.map(n => Math.floor((n + 1) / 2));
const marchedTexel = (block, size, frame) => block.map((b, i) => Math.min(2 * b + phaseOffset(frame)[i], size[i] - 1));

test('the shader holds the schedule that is tested here', () => {
  assert.match(schedule, /int p = frame % 4;\n {2}return ivec2\(p == 1 \|\| p == 2 \? 1 : 0, p == 1 \|\| p == 3 \? 1 : 0\);/);
  assert.match(schedule, /return \(size \+ 1\) \/ 2;/);
  assert.match(schedule, /return min\(2 \* block \+ cloud_phase_offset\(frame\), size - 1\);/);
});

test('every texel is marched within any 4 frames, also in odd buffers and across the frame counter wrap', () => {
  assert.equal(FRAME_WRAP % 4, 0);
  for (const size of [[8, 6], [9, 7], [1, 1], [341, 3]]) {
    const blocks = blockCount(size);
    for (const start of [0, 1, 2, 3, FRAME_WRAP - 2]) {
      const seen = new Set();
      for (let i = 0; i < 4; i++) {
        const frame = (start + i) % FRAME_WRAP;
        const now = new Set();
        for (let x = 0; x < blocks[0]; x++) {
          for (let y = 0; y < blocks[1]; y++) {
            const t = marchedTexel([x, y], size, frame);
            assert.ok(t[0] >= 0 && t[0] < size[0] && t[1] >= 0 && t[1] < size[1]);
            assert.deepEqual(t.map(v => Math.floor(v / 2)), [x, y], 'a block marches its own texel');
            now.add(t.join());
          }
        }
        assert.equal(now.size, blocks[0] * blocks[1], 'one texel per block');
        for (const t of now) seen.add(t);
      }
      assert.equal(seen.size, size[0] * size[1], `size ${size}, start ${start}`);
    }
  }
});

test('the jitter steps once per march of a texel', () => {
  assert.match(march, /#define CLOUD_JITTER_FRAME \(frameCounter \/ 4\)/);
  for (let frame = 0; frame < 40; frame += 4) {
    assert.equal(Math.floor((frame + 4) / 4) - Math.floor(frame / 4), 1);
  }
});

const sizesOf = name => [...properties.matchAll(new RegExp(String.raw`^size\.buffer\.${name} = ([\d.]+) ([\d.]+)$`, 'gm'))]
  .map(m => [Number(m[1]), Number(m[2])]);

test('the sample buffer and the dispatch cover every block at every screen size', () => {
  // The three lines of each list follow the tiers 3, 2 and 1.
  const full = sizesOf('colortex9');
  const samples = sizesOf('colortex15');
  const groups = [...march.matchAll(/const vec2 workGroupsRender = vec2\(([\d.]+), ([\d.]+)\);/g)].map(m => [Number(m[1]), Number(m[2])]);
  assert.equal(full.length, 3);
  assert.equal(samples.length, 3);
  assert.equal(groups.length, 3);
  const f32 = Math.fround;
  for (let tier = 0; tier < 3; tier++) {
    for (let axis = 0; axis < 2; axis++) {
      for (let view = axis === 0 ? 640 : 360; view <= 7680; view++) {
        // Sizes with a decimal point are relative and truncated.
        const n = Math.trunc(f32(view * f32(full[tier][axis])));
        const blocks = Math.floor((n + 1) / 2);
        const held = Math.trunc(f32(view * f32(samples[tier][axis])));
        const need = axis === 0 ? 2 * blocks : blocks;
        assert.ok(held >= need, `tier line ${tier}, axis ${axis}, view ${view}: ${held} < ${need}`);
        assert.ok(Math.floor(view * groups[tier][axis]) >= blocks, `dispatch, tier line ${tier}, view ${view}`);
      }
    }
  }
});

const WIND = wind.match(/const vec2 CLOUD_WIND_VEC = vec2\(([\d.]+), ([\d.]+)\);/).slice(1).map(Number);
const constant = (text, name) => Number(text.match(new RegExp(String.raw`${name} = ([\d.]+);`))[1]);

// A feature of the density field is a fixed material point m = p.xz + CLOUD_WIND_VEC * windk * time.
const worldAt = (m, windk, time) => [m[0] - WIND[0] * windk * time, m[1] - WIND[1] * windk * time];

const prevRel = (dir, dist, windk, cam, prevCam, dt) => {
  const drift = WIND.map(w => w * (windk * Math.min(Math.max(dt, 0), constant(temporal, 'CLOUD_DT_MAX'))));
  return [
    dir[0] * dist + (cam[0] - prevCam[0]) + drift[0],
    dir[1] * dist + (cam[1] - prevCam[1]),
    dir[2] * dist + (cam[2] - prevCam[2]) + drift[1],
  ];
};

test('the shader holds the reprojection that is tested here', () => {
  assert.match(temporal, /vec2 drift = CLOUD_WIND_VEC \* \(windk \* clamp\(frameTime, 0\.0, CLOUD_DT_MAX\)\);/);
  assert.match(temporal, /return dir \* dist \+ \(cameraPosition - previousCameraPosition\) \+ vec3\(drift\.x, 0\.0, drift\.y\);/);
  // The density and the weather map sample the field at the position plus the wind drift.
  assert.match(density, /CLOUD_R15 \* \(p\.xz \+ cloud_wind\(t\)\)/);
  assert.match(read('include/sky/clouds/weather.glsl'), /cloud_fields_large\(xz \+ cloud_wind\(t\), t,/);
});

test('the previous position of a cloud feature holds the camera motion and the wind of its layer', () => {
  const layers = [1, constant(thin, 'CLOUD_ALTO_WIND'), constant(thin, 'CLOUD_CIRRUS_WIND')];
  assert.deepEqual(layers, [1, 1.25, 1.6]);
  assert.match(thin, /cloud_wind\(time \* CLOUD_ALTO_WIND\)/);
  assert.match(thin, /cloud_wind\(time \* CLOUD_CIRRUS_WIND\)/);
  const time = 812.4;
  const dt = 1 / 60;
  const prevCam = [100, 80, -40];
  const cam = [100.2, 80.05, -39.9];
  for (const windk of layers) {
    const m = [5000, -700];
    const now = worldAt(m, windk, time);
    const before = worldAt(m, windk, time - dt);
    const rel = [now[0] - cam[0], 400 - cam[1], now[1] - cam[2]];
    const dist = Math.hypot(...rel);
    const got = prevRel(rel.map(v => v / dist), dist, windk, cam, prevCam, dt);
    const want = [before[0] - prevCam[0], 400 - prevCam[1], before[1] - prevCam[2]];
    got.forEach((v, i) => assert.ok(Math.abs(v - want[i]) < 1e-9, `axis ${i}, wind ${windk}: ${v} against ${want[i]}`));
  }
});

test('a long frame limits the drift', () => {
  const got = prevRel([0, 1, 0], 100, 1, [0, 0, 0], [0, 0, 0], 5);
  assert.ok(Math.abs(got[0] - WIND[0] * constant(temporal, 'CLOUD_DT_MAX')) < 1e-12);
});

test('the history weights of the cubic read sum to 1 and give the texel itself at a texel centre', () => {
  const weights = f => [-0.5 * f ** 3 + f * f - 0.5 * f, 1.5 * f ** 3 - 2.5 * f * f + 1, -1.5 * f ** 3 + 2 * f * f + 0.5 * f, 0.5 * f ** 3 - 0.5 * f * f];
  assert.match(temporal, /return vec4\(-0\.5 \* f3 \+ f2 - 0\.5 \* f, 1\.5 \* f3 - 2\.5 \* f2 \+ 1\.0, -1\.5 \* f3 \+ 2\.0 \* f2 \+ 0\.5 \* f, 0\.5 \* f3 - 0\.5 \* f2\);/);
  assert.deepEqual(weights(0).map(v => v + 0), [0, 1, 0, 0]);
  for (const f of [0.1, 0.5, 0.93]) assert.ok(Math.abs(weights(f).reduce((a, b) => a + b, 0) - 1) < 1e-12);
});

test('the two dev defines of shaders.properties repeat settings.glsl and are off', () => {
  for (const name of ['CLOUD_DEV_REPROJECT', 'CLOUD_DEV_AMORTIZE']) {
    for (const text of [settings, properties]) {
      assert.match(text, new RegExp(String.raw`^#define ${name} 0$`, 'm'), name);
    }
  }
});

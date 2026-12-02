import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const shaders = path.resolve(import.meta.dirname, '..', '..', 'shaders');
const read = file => fs.readFileSync(path.join(shaders, file), 'utf8');
const map = read('include/sky/skymap.glsl');
const pass = read('program/deferred_skymap.glsl');
const constant = name => Number(map.match(new RegExp(String.raw`${name} = (-?[\d.]+);`))[1]);

// Iris wraps frameCounter here.
const FRAME_WRAP = 720720;
const BAND_ROWS = 8;
const FRONT_PERIOD = 4;
const BEHIND_PERIOD = constant('SKYMAP_BEHIND_PERIOD');
const BEHIND_COS = constant('SKYMAP_BEHIND_COS');
const CAP_R = constant('SKYMAP_CAP_R');

const marched = (row, frame, period) => (((row >> 3) + frame) & (period - 1)) === 0;

function behind(disc, fwd) {
  const r = Math.hypot(...disc);
  const f = Math.hypot(...fwd);
  return r > CAP_R && f > 0.1 && disc[0] * fwd[0] + disc[1] * fwd[1] < BEHIND_COS * r * f;
}

const at = (deg, r) => [r * Math.cos(deg * Math.PI / 180), r * Math.sin(deg * Math.PI / 180)];

test('the zone behind starts 100 degrees from the view azimuth and leaves the zenith cap', () => {
  assert.ok(Math.abs(BEHIND_COS - Math.cos(100 * Math.PI / 180)) < 1e-5);
  const fwd = [0.7, 0];
  for (const sign of [1, -1]) {
    assert.equal(behind(at(sign * 99, 0.8), fwd), false);
    assert.equal(behind(at(sign * 101, 0.8), fwd), true);
  }
  assert.equal(behind(at(180, CAP_R - 0.01), fwd), false);
  assert.equal(behind(at(180, CAP_R + 0.01), fwd), true);
  assert.equal(behind(at(180, 0.8), [0.05, 0]), false, 'a view straight up or down has no zone behind');
});

test('every row is marched exactly once per period, at any start frame', () => {
  for (const period of [FRONT_PERIOD, BEHIND_PERIOD]) {
    for (const row of [0, 7, 8, 63, 215, 431]) {
      for (const start of [0, 1, 17, 100000]) {
        let hits = 0;
        for (let f = start; f < start + period; f++) hits += marched(row, f, period) ? 1 : 0;
        assert.equal(hits, 1, `period ${period} row ${row} start ${start}`);
      }
    }
  }
});

test('the periods divide the frame counter wrap and the frames behind are a subset of the front frames', () => {
  for (const period of [FRONT_PERIOD, BEHIND_PERIOD]) assert.equal(FRAME_WRAP % period, 0);
  for (let f = 0; f < 64; f++) {
    if (marched(40, f, BEHIND_PERIOD)) assert.ok(marched(40, f, FRONT_PERIOD));
  }
});

test('the jitter step per update is the same behind as in front', () => {
  assert.equal(FRONT_PERIOD << constant('SKYMAP_BEHIND_JITTER_SHIFT'), BEHIND_PERIOD);
});

test('the marched share of a level view is near 17.5 percent, down from 25', () => {
  const size = 216;
  let share = 0;
  let texels = 0;
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const disc = [(x + 0.5) / size * 2 - 1, (y + 0.5) / size * 2 - 1];
      if (Math.hypot(...disc) > 1) continue;
      texels++;
      share += 1 / (behind(disc, [1, 0]) ? BEHIND_PERIOD : FRONT_PERIOD);
    }
  }
  assert.ok(Math.abs(share / texels - 0.175) < 0.005, String(share / texels));
});

const seen = read('include/sky/skymap_seen.glsl');
const seenConstant = name => Number(seen.match(new RegExp(String.raw`${name} = (\d+);`))[1]);
const IDLE_PERIOD = seenConstant('SKYMAP_IDLE_PERIOD');
const SEEN_FRAMES = seenConstant('SKYMAP_SEEN_FRAMES');

test('with no water every row is still updated once per idle period, with the same jitter step', () => {
  for (const row of [0, 8, 215]) {
    let hits = 0;
    for (let f = 500; f < 500 + IDLE_PERIOD; f++) hits += marched(row, f, IDLE_PERIOD) ? 1 : 0;
    assert.equal(hits, 1);
  }
  assert.equal(FRONT_PERIOD << seenConstant('SKYMAP_IDLE_JITTER_SHIFT'), IDLE_PERIOD);
});

// The idle period does not divide the counter wrap, so one cycle there is irregular.
test('the idle refresh never leaves a gap of more than 80 frames, also across the counter wrap', () => {
  for (let band = 0; band < IDLE_PERIOD; band++) {
    let last = null;
    for (let i = -3 * IDLE_PERIOD; i < 3 * IDLE_PERIOD; i++) {
      if (!marched(band * BAND_ROWS, (i + FRAME_WRAP) % FRAME_WRAP, IDLE_PERIOD)) continue;
      if (last !== null) assert.ok(i - last <= 80, `band ${band} gap ${i - last}`);
      last = i;
    }
  }
});

test('the water flag survives the 8 bit round trip and ends after SKYMAP_SEEN_FRAMES counts', () => {
  const store = v => Math.round(Math.min(Math.max(v, 0), 1) * 255) / 255;
  assert.ok(SEEN_FRAMES > 1 && SEEN_FRAMES <= 255);
  let b = store(SEEN_FRAMES / 255);
  let frames = 0;
  while (!(b < 0.5 / 255) && frames < 1000) {
    b = store(b - 1 / 255);
    frames++;
  }
  assert.equal(frames, SEEN_FRAMES);
});

test('the shader uses the formulas tested here', () => {
  assert.match(seen, /bool idle = s\.b < 0\.5 \/ 255\.0;/);
  assert.match(seen, /s\.b -= 1\.0 \/ 255\.0;/);
  assert.match(map, /return r > SKYMAP_CAP_R && f > 0\.1 && dot\(disc, fwd\) < SKYMAP_BEHIND_COS \* r \* f;/);
  assert.match(pass, /if \(\(\(\(px\.y >> 3\) \+ frameCounter\) & \(period - 1\)\) != 0\)/);
  assert.equal(BAND_ROWS, 1 << 3);
});

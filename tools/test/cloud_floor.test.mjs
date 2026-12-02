import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const dir = path.resolve(import.meta.dirname, '..', '..', 'shaders', 'include', 'sky', 'clouds');
const read = file => fs.readFileSync(path.join(dir, file), 'utf8');

// Cloud bottoms may hang below the slab base. If the march starts at the base, or the density cuts at the base before
// the base noise is added, every bottom ends on one flat line.
test('the march starts below the slab base by the same amount the density allows, both in blocks', () => {
  assert.match(read('config.glsl'), /const float CLOUD_BASE_DROP = \d+\.0;/);
  assert.match(read('march.glsl'), /float y0 = sl\.x - CLOUD_BASE_DROP;/);
  assert.match(read('density.glsl'), /h0 < -CLOUD_BASE_DROP \/ sl\.y/);
});

test('the base noise is added before samples under the base are rejected', () => {
  const density = read('density.glsl');
  const reject = density.indexOf('hb <= 0.0');
  assert.ok(reject > 0, 'no reject on the dented base height');
  assert.ok(density.indexOf('float hb = ') < reject);
  assert.doesNotMatch(density, /h < 0\.0 \|\| h > 1\.0/);
});

test('the dents are set in blocks, so a thin rain deck is dented as much as a thick layer, and rain does not damp them', () => {
  const density = read('density.glsl');
  assert.match(density, /float noise_span = CLOUD_BASE_NOISE \* /);
  const hb = density.match(/float hb = [^;]+;/)[0];
  assert.match(hb, /noise_span/);
  assert.match(hb, /CLOUD_BASE_FINE/);
  assert.match(hb, /CLOUD_BASE_ROLL/);
  assert.match(hb, /\/ sl\.y/);
  assert.doesNotMatch(hb, /rk/);
});

test('the fade below eye level is the same by day and by night', () => {
  assert.match(read('march.glsl'), /float fade = smoothstep\(-0\.16, -0\.1, dir\.y\)/);
});

test('cloud_span cuts at the same elevation where the fade is already 0', () => {
  assert.match(read('march.glsl'), /if \(dir\.y < -0\.16\) \{\n    return false;/);
});

test('the 1500 block window starts where the ray enters the real slab, not the dropped shell', () => {
  const march = read('march.glsl');
  assert.match(march, /float tw = 0\.0;/);
  assert.match(march, /t1 = min\(min\(t1, tw \+ 1500\.0\), CLOUD_RANGE_END\);/);
  assert.match(march, /cloud_roots\(b, cb, blo, bhi\)/);
});

test('a camera between the dropped shell and the base counts as inside, so the near fade applies', () => {
  assert.match(read('march.glsl'), /bool inside = cy > sl\.x - CLOUD_BASE_DROP && cy < y1;/);
});

test('the density leaves early on the bounds of the base noise before it computes the noises', () => {
  const density = read('density.glsl');
  const bound = density.indexOf('hb_max');
  const bn = density.indexOf('float bn = ');
  const roll = density.indexOf('float roll = ');
  assert.ok(bound > 0 && bound < bn, 'the bound of all three terms is tested before the first noise');
  assert.match(density, /float hb_part = /);
  assert.ok(density.indexOf('hb_part') < roll, 'the bound with the roll term at its maximum is tested before the roll noise');
});

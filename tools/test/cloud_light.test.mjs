import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const file = path.resolve(import.meta.dirname, '..', '..', 'shaders', 'include', 'sky', 'clouds', 'light.glsl');
const source = fs.readFileSync(file, 'utf8');

const smoothstep = (a, b, x) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
};
const edges = name => source.match(new RegExp(`float ${name} = luma\\(\\w+\\) \\* smoothstep\\(([-\\d.]+), ([-\\d.]+),`))
  .slice(1).map(Number);

test('the cloud light direction cannot swap to the moon while the sun is above the horizon', () => {
  const [a, b] = edges('seen_moon');
  for (let y = 0.02; y <= 0.5; y += 0.01) assert.equal(smoothstep(a, b, -y), 0, `moon counts at sun height ${y}`);
});

test('the cloud light direction cannot stay on the sun once the sun is well below the horizon', () => {
  const [a, b] = edges('seen_day');
  for (let y = -0.08; y >= -0.5; y -= 0.01) assert.equal(smoothstep(a, b, y), 0, `sun counts at sun height ${y}`);
});

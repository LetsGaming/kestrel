import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const dir = path.resolve(import.meta.dirname, '..', '..', 'shaders', 'include', 'sky', 'clouds');
const read = file => fs.readFileSync(path.join(dir, file), 'utf8');
const ERODE = Number(read('config.glsl').match(/CLOUD_P_ERODE\s*=?\s*([\d.]+)/)[1]);

test('the early zero of a light tap never rejects a sample that the full formula would keep', () => {
  let seed = 7;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 200000; i++) {
    const d0 = rnd() * 1.6;
    const rk = i % 2 ? rnd() : 0;
    const hf = rnd();
    const e1 = rnd();
    const we = 0.6 * (1 - 0.3 * hf);
    const d1 = eterm => d0 - ERODE * eterm * (1 + 0.5 * (1 - d0)) * (1 + 0.6 * rk) + 0.03 + 0.2 * rk;
    const full = d1((1 - we) * e1 * e1 + we * 0.25);
    const bound = d1(we * 0.25);
    assert.ok(full <= bound + 1e-12, `d0 ${d0} rk ${rk} hf ${hf}`);
  }
});

test('the bound in the shader is the formula tested here', () => {
  const src = read('density.glsl');
  assert.match(src, /float d1_max = d0 - CLOUD_P_ERODE \* \(we0 \* 0\.25\) \* \(1\.0 \+ 0\.5 \* \(1\.0 - d0\)\) \* \(1\.0 \+ 0\.6 \* rk\) \+ 0\.03 \+ 0\.2 \* rk;/);
  assert.match(src, /float eros = CLOUD_P_ERODE \* eterm \* \(1\.0 \+ 0\.5 \* \(1\.0 - d0\)\);/);
  assert.match(src, /float d1 = d0 - eros \* \(1\.0 \+ 0\.6 \* rk\) \+ 0\.03 \+ 0\.2 \* rk \+/);
});

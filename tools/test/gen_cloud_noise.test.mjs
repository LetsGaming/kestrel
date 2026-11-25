import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { test } from 'node:test';

const root = path.resolve(import.meta.dirname, '..', '..');
const gen = path.join(root, 'tools', 'gen_cloud_noise.mjs');
const texDir = path.join(root, 'shaders', 'textures');

const TEXTURES = [
  { name: 'cloud_shape.bin', n: 64 },
  { name: 'cloud_detail.bin', n: 32 },
];

function load({ name, n }) {
  const buf = fs.readFileSync(path.join(texDir, name));
  return { name, n, buf };
}

const at = (t, x, y, z, c) => t.buf[(((z * t.n + y) * t.n + x) * 4) + c];

function channelStats(t, c) {
  const count = t.n ** 3;
  let sum = 0;
  let lo = 255;
  let hi = 0;
  for (let i = 0; i < count; i++) {
    const v = t.buf[i * 4 + c];
    sum += v;
    if (v < lo) lo = v;
    if (v > hi) hi = v;
  }
  return { mean: sum / count / 255, lo, hi };
}

// Mean absolute difference per slice pair along one axis. Pair i is slice i against slice i+1; the last pair wraps
// to slice 0. A tileable texture has a wrapped pair that looks like any interior pair.
function pairDiffs(t, c, axis) {
  const n = t.n;
  const out = [];
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    let sum = 0;
    for (let a = 0; a < n; a++) {
      for (let b = 0; b < n; b++) {
        const p = axis === 0 ? [i, a, b] : axis === 1 ? [a, i, b] : [a, b, i];
        const q = axis === 0 ? [j, a, b] : axis === 1 ? [a, j, b] : [a, b, j];
        sum += Math.abs(at(t, ...p, c) - at(t, ...q, c));
      }
    }
    out.push(sum / (n * n));
  }
  return out;
}

test('files have the expected byte length (RGBA8, x fastest)', () => {
  for (const spec of TEXTURES) {
    const t = load(spec);
    assert.equal(t.buf.length, spec.n ** 3 * 4, spec.name);
  }
});

test('regenerating gives the same bytes as the committed files (determinism)', () => {
  const r = spawnSync(process.execPath, [gen, '--check'], { encoding: 'utf8', timeout: 120000 });
  assert.equal(r.status, 0, r.stdout + r.stderr);
  for (const spec of TEXTURES) assert.match(r.stdout, new RegExp(`OK\\s+${spec.name}`));
});

test('the committed files hash to the generator output hashes', () => {
  const r = spawnSync(process.execPath, [gen, '--check'], { encoding: 'utf8', timeout: 120000 });
  for (const spec of TEXTURES) {
    const line = r.stdout.split(/\r?\n/).find((l) => l.includes(spec.name + ' '));
    const hash = createHash('sha256').update(fs.readFileSync(path.join(texDir, spec.name))).digest('hex');
    assert.ok(line.includes(hash), spec.name);
  }
});

test('each channel has a mean between 0.2 and 0.8 and uses at least 80 percent of the range', () => {
  for (const spec of TEXTURES) {
    const t = load(spec);
    for (let c = 0; c < 4; c++) {
      const s = channelStats(t, c);
      console.log(`${spec.name} ch${c} mean ${s.mean.toFixed(3)} min ${s.lo} max ${s.hi}`);
      assert.ok(s.mean >= 0.2 && s.mean <= 0.8, `${spec.name} ch${c} mean ${s.mean}`);
      assert.ok(s.hi - s.lo >= 0.8 * 255, `${spec.name} ch${c} range ${s.lo}..${s.hi}`);
    }
  }
});

test('textures are tileable: the wrapped slice pair is not an outlier among the interior pairs', () => {
  for (const spec of TEXTURES) {
    const t = load(spec);
    for (let c = 0; c < 4; c++) {
      for (let axis = 0; axis < 3; axis++) {
        const d = pairDiffs(t, c, axis);
        const wrap = d.pop();
        const mean = d.reduce((s, v) => s + v, 0) / d.length;
        const std = Math.sqrt(d.reduce((s, v) => s + (v - mean) ** 2, 0) / d.length);
        console.log(`${spec.name} ch${c} axis${'xyz'[axis]} wrap ${wrap.toFixed(2)} interior ${mean.toFixed(2)} std ${std.toFixed(2)}`);
        assert.ok(wrap <= mean + 3 * std, `${spec.name} ch${c} axis ${axis}: wrap ${wrap} interior ${mean} std ${std}`);
      }
    }
  }
});

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { findBinary } from '../check_glsl.mjs';
import { checkVoxy, voxyHeader } from '../check_voxy.mjs';

let bin = null;
try { bin = findBinary(); } catch { /* no glslang on this machine */ }

test('voxy header declares the voxy.json uniforms', () => {
  const h = voxyHeader('world0');
  assert.match(h, /uniform int frameCounter;/);
  assert.match(h, /struct VoxyFragmentParameters/);
});

test('voxy programs compile', { skip: !bin }, () => {
  const bad = checkVoxy({ bin }).filter(r => r.errs.length);
  assert.deepEqual(bad.map(r => `${r.label}: ${r.errs[0].file}:${r.errs[0].line} ${r.errs[0].msg}`), []);
});

test('a dimension or variant that does not exist exits with 2', { skip: !bin }, async () => {
  const { spawnSync } = await import('node:child_process');
  const run = (...args) => spawnSync(process.execPath, ['tools/check_voxy.mjs', ...args], { cwd: new URL('../..', import.meta.url), encoding: 'utf8' });
  assert.equal(run('--dim', 'world9').status, 2);
  assert.equal(run('--variant', 'nope').status, 2);
});

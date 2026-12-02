import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { spawnSync } from 'node:child_process';
import os from 'node:os';
import path from 'node:path';
import { compareTrees, derivedNames, referencing, unknownOptions } from '../compiled_identity.mjs';
import { findBinary } from '../check_glsl.mjs';

let bin = null;
try { bin = findBinary(); } catch { /* no glslang on this machine */ }
const gl = (name, fn) => test(name, { skip: !bin }, fn);
const made = [];
after(() => { for (const dir of made) fs.rmSync(dir, { recursive: true, force: true }); });

const FRAG = `#version 330 core
#include "/settings.glsl"
#include "/lib.glsl"
uniform float gain;
uniform float other;
in vec2 uv;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 color;
void main() {
  color = vec4(shade(uv.x * gain), 0.0, 0.0, 1.0);
}
`;
const LIB = `float shade(float x) {
  return x * 0.5 + float(MODE);
}
`;
const SETTINGS = '#define MODE 1 //[1 2]\n';

function pack(files = {}) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'kx_pack_'));
  made.push(root);
  const all = { 'world0/final.fsh': FRAG, 'lib.glsl': LIB, 'settings.glsl': SETTINGS, ...files };
  for (const [rel, text] of Object.entries(all)) {
    const file = path.join(root, 'shaders', rel);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, text);
  }
  return root;
}

const run = async (b, opts) => compareTrees({ a: pack(), b: pack(b), ...opts });

gl('an unchanged pack passes', async () => {
  const r = await run({});
  assert.equal(r.ok, true);
});

gl('extracting a function and renaming a local passes', async () => {
  const lib = `float half_of(float value) {
  return value * 0.5;
}
float shade(float x) {
  float halved = half_of(x);
  return halved + float(MODE);
}
`;
  const r = await run({ 'lib.glsl': lib });
  assert.deepEqual(r.differ, []);
  assert.equal(r.ok, true);
});

gl('a changed constant fails, also with CRLF line ends', async () => {
  const lib = LIB.replace('0.5', '0.5001');
  assert.equal((await run({ 'lib.glsl': lib })).ok, false);
  assert.equal((await run({ 'lib.glsl': lib.replace(/\n/g, '\r\n') })).ok, false);
});

gl('a different uniform fails', async () => {
  const r = await run({ 'world0/final.fsh': FRAG.replace('uv.x * gain', 'uv.x * other') });
  assert.equal(r.ok, false);
});

gl('a moved fragment output location fails', async () => {
  const r = await run({ 'world0/final.fsh': FRAG.replace('location = 0', 'location = 1') });
  assert.equal(r.ok, false);
});

gl('a changed render target comment fails', async () => {
  const r = await run({ 'world0/final.fsh': FRAG.replace('RENDERTARGETS: 0', 'RENDERTARGETS: 3') });
  assert.equal(r.ok, false);
  assert.match(r.meta.join('\n'), /RENDERTARGETS/);
});

gl('a buffer directive may move between programs but may not change', async () => {
  const directive = '/*\nconst int colortex0Format = RGBA16F;\n*/\n';
  const a = pack({ 'world0/final.fsh': FRAG + directive, 'world0/composite.fsh': FRAG });
  const moved = pack({ 'world0/final.fsh': FRAG, 'world0/composite.fsh': FRAG + directive });
  const changed = pack({ 'world0/final.fsh': FRAG + directive.replace('RGBA16F', 'RGBA8'), 'world0/composite.fsh': FRAG });
  assert.equal((await compareTrees({ a, b: moved })).ok, true);
  assert.equal((await compareTrees({ a, b: changed })).ok, false);
});

gl('a program that does not compile on both sides fails', async () => {
  const bad = pack({ 'world0/final.fsh': FRAG.replace('shade(', 'missing(') });
  const r = await compareTrees({ a: bad, b: bad });
  assert.equal(r.ok, false);
  assert.equal(r.failed.length, 1);
});

gl('an added or removed program fails', async () => {
  const r = await run({ 'world0/composite.fsh': FRAG });
  assert.equal(r.ok, false);
});

gl('option overrides reach both trees', async () => {
  const lib = LIB.replace('float(MODE)', '(MODE == 1 ? 1.0 : 3.0)');
  assert.equal((await run({ 'lib.glsl': lib })).ok, true);
  assert.equal((await run({ 'lib.glsl': lib }, { sets: { MODE: '2' } })).ok, false);
});

const DERIVED_SETTINGS = `#define EDGE_SMOOTHING 0 //[0 1 2]
#define OTHER 5 //[5 6]
#if EDGE_SMOOTHING == 2
#define TAA_ENABLED 1
#else
#define TAA_ENABLED 0
#endif
#define AA_FXAA (TAA_ENABLED == 0)
#define UNRELATED 3
`;

test('names set inside an #if on the option, and names derived from those, are derived', () => {
  const names = derivedNames(DERIVED_SETTINGS, 'EDGE_SMOOTHING');
  assert.deepEqual([...names].sort(), ['AA_FXAA', 'EDGE_SMOOTHING', 'TAA_ENABLED']);
  assert.deepEqual([...derivedNames(DERIVED_SETTINGS, 'OTHER')], ['OTHER']);
});

test('a program that uses only a derived name is reached by the option', () => {
  const root = pack({ 'settings.glsl': DERIVED_SETTINGS, 'lib.glsl': LIB.replace('float(MODE)', 'float(TAA_ENABLED)') });
  const reached = referencing(root, 'EDGE_SMOOTHING');
  assert.equal(reached('world0/final.fsh'), true);
  assert.equal(referencing(root, 'OTHER')('world0/final.fsh'), false);
});

test('an option name that does not exist is reported', () => {
  const root = pack({ 'settings.glsl': DERIVED_SETTINGS });
  assert.deepEqual(unknownOptions(root, ['EDGE_SMOOTHING', 'EDGE_SMOOTHNG', 'OTHER']), ['EDGE_SMOOTHNG']);
});

test('--set with a misspelled option name exits with 2 and names it', () => {
  const root = pack({ 'settings.glsl': DERIVED_SETTINGS });
  const r = spawnSync(process.execPath, ['tools/compiled_identity.mjs', '--a', root, '--b', root, '--set', 'EDGE_SMOOTHNG=2'], { cwd: path.resolve(import.meta.dirname, '..', '..'), encoding: 'utf8' });
  assert.equal(r.status, 2);
  assert.match(r.stderr, /EDGE_SMOOTHNG/);
});

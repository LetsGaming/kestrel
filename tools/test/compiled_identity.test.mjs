import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { compareTrees } from '../compiled_identity.mjs';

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
  const all = { 'world0/final.fsh': FRAG, 'lib.glsl': LIB, 'settings.glsl': SETTINGS, ...files };
  for (const [rel, text] of Object.entries(all)) {
    const file = path.join(root, 'shaders', rel);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, text);
  }
  return root;
}

const run = async (b, opts) => compareTrees({ a: pack(), b: pack(b), ...opts });

test('an unchanged pack passes', async () => {
  const r = await run({});
  assert.equal(r.ok, true);
});

test('extracting a function and renaming a local passes', async () => {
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

test('a changed constant fails, also with CRLF line ends', async () => {
  const lib = LIB.replace('0.5', '0.5001');
  assert.equal((await run({ 'lib.glsl': lib })).ok, false);
  assert.equal((await run({ 'lib.glsl': lib.replace(/\n/g, '\r\n') })).ok, false);
});

test('a different uniform fails', async () => {
  const r = await run({ 'world0/final.fsh': FRAG.replace('uv.x * gain', 'uv.x * other') });
  assert.equal(r.ok, false);
});

test('a moved fragment output location fails', async () => {
  const r = await run({ 'world0/final.fsh': FRAG.replace('location = 0', 'location = 1') });
  assert.equal(r.ok, false);
});

test('a changed render target comment fails', async () => {
  const r = await run({ 'world0/final.fsh': FRAG.replace('RENDERTARGETS: 0', 'RENDERTARGETS: 3') });
  assert.equal(r.ok, false);
  assert.match(r.meta.join('\n'), /RENDERTARGETS/);
});

test('a buffer directive may move between programs but may not change', async () => {
  const directive = '/*\nconst int colortex0Format = RGBA16F;\n*/\n';
  const a = pack({ 'world0/final.fsh': FRAG + directive, 'world0/composite.fsh': FRAG });
  const moved = pack({ 'world0/final.fsh': FRAG, 'world0/composite.fsh': FRAG + directive });
  const changed = pack({ 'world0/final.fsh': FRAG + directive.replace('RGBA16F', 'RGBA8'), 'world0/composite.fsh': FRAG });
  assert.equal((await compareTrees({ a, b: moved })).ok, true);
  assert.equal((await compareTrees({ a, b: changed })).ok, false);
});

test('a program that does not compile on both sides fails', async () => {
  const bad = pack({ 'world0/final.fsh': FRAG.replace('shade(', 'missing(') });
  const r = await compareTrees({ a: bad, b: bad });
  assert.equal(r.ok, false);
  assert.equal(r.failed.length, 1);
});

test('an added or removed program fails', async () => {
  const r = await run({ 'world0/composite.fsh': FRAG });
  assert.equal(r.ok, false);
});

test('option overrides reach both trees', async () => {
  const lib = LIB.replace('float(MODE)', '(MODE == 1 ? 1.0 : 3.0)');
  assert.equal((await run({ 'lib.glsl': lib })).ok, true);
  assert.equal((await run({ 'lib.glsl': lib }, { sets: { MODE: '2' } })).ok, false);
});

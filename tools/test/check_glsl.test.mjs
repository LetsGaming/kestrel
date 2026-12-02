import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { findBinary, packTree, preprocess } from '../check_glsl.mjs';
import { configurationsFor } from '../lib/option_sets.mjs';

const repo = path.resolve(import.meta.dirname, '..', '..');
let bin = null;
try { bin = findBinary(); } catch { /* no glslang on this machine */ }

const FINAL = `#version 330 core
#include "/settings.glsl"
#include "/lib.glsl"
in vec2 uv;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 color;
void main() {
  color = vec4(shade(uv.x), 0.0, 0.0, 1.0);
}
`;
const LIB = `float shade(float x) {
#if CLOUD_QUALITY == 0
  return x +;
#else
  return x * 0.5;
#endif
}
`;

function miniPack() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'kx_glsl_'));
  const files = {
    'world0/final.fsh': FINAL,
    'lib.glsl': LIB,
    'settings.glsl': '#define CLOUD_QUALITY 1 //[0 1]\n',
    'shaders.properties': 'profile.LOW = CLOUD_QUALITY=0\nprofile.HIGH = CLOUD_QUALITY=1\n',
  };
  for (const [rel, text] of Object.entries(files)) {
    const file = path.join(root, 'shaders', rel);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, text);
  }
  return root;
}

const run = (...args) => spawnSync(process.execPath, ['tools/check_glsl.mjs', ...args], { cwd: repo, encoding: 'utf8' });

test('the programs get the macros that Iris defines for the hand render stages', () => {
  const tree = packTree('deferred');
  const { source } = preprocess('world0/gbuffers_armor_glint.fsh', tree);
  assert.match(source, /#define MC_RENDER_STAGE_HAND_SOLID \d+/);
  assert.match(source, /#define MC_RENDER_STAGE_HAND_TRANSLUCENT \d+/);
});

test('the default check covers the defaults and every preset of the pack', () => {
  const names = configurationsFor('presets', repo).map(c => c.name);
  assert.equal(names[0], 'defaults');
  const props = fs.readFileSync(path.join(repo, 'shaders', 'shaders.properties'), 'utf8');
  const profiles = [...props.matchAll(/^profile\.(\w+)\s*=/gm)].map(m => `profile ${m[1]}`);
  assert.ok(profiles.length >= 5);
  assert.deepEqual(names.slice(1), profiles);
  assert.deepEqual(configurationsFor('defaults', repo).map(c => c.name), ['defaults']);
});

test('a compile error in a branch that only a preset enables fails the default check', { skip: !bin }, () => {
  const root = miniPack();
  assert.equal(run('--root', root, '--configs', 'defaults').status, 0);
  const r = run('--root', root);
  assert.equal(r.status, 1, r.stdout + r.stderr);
  assert.match(r.stdout, /profile LOW/);
});

test('a filter that matches no program exits with 2', { skip: !bin }, () => {
  const r = run('--file', 'no_such_program_name');
  assert.equal(r.status, 2);
  assert.match(r.stderr, /no programs/i);
});

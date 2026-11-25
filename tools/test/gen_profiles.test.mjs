import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseSettings, parseProperties, resolveProfile } from '../check_options.mjs';
import { generateProfiles, readTable, PROFILE_NAMES, rewriteProperties } from '../gen_profiles.mjs';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const settingsText = fs.readFileSync(path.join(REPO, 'shaders', 'settings.glsl'), 'utf8');
const propsText = fs.readFileSync(path.join(REPO, 'shaders', 'shaders.properties'), 'utf8');
const { options } = parseSettings(settingsText);
const table = readTable();

// Iris applies only the options a profile line names. This models that.
function applyProfile(state, name, profiles) {
  const errors = [];
  const resolved = resolveProfile(name, { options, profiles }, errors);
  assert.deepEqual(errors, []);
  const named = new Set();
  for (const tok of profiles.get(name)) named.add(tok.replace(/^!/, '').split('=')[0]);
  const next = { ...state };
  for (const n of named) next[n] = resolved[n];
  return next;
}

test('shaders.properties profile lines match the table', () => {
  assert.equal(rewriteProperties(propsText, generateProfiles(options, table)), propsText);
});

test('switching profiles sets every option except accessibility options', () => {
  const { profiles } = parseProperties(propsText);
  const acc = new Set(table.accessibility);
  const custom = {};
  for (const o of options.values()) custom[o.name] = o.allowed.find(v => v !== o.default) ?? o.default;
  for (const a of PROFILE_NAMES) {
    for (const b of PROFILE_NAMES) {
      const start = applyProfile(custom, a, profiles);
      const after = applyProfile({ ...start, ...Object.fromEntries([...options.values()].map(o => [o.name, custom[o.name]])) }, b, profiles);
      const want = resolveProfile(b, { options, profiles }, []);
      for (const o of options.values()) {
        if (acc.has(o.name)) assert.equal(after[o.name], custom[o.name], `${a}->${b}: ${o.name} must keep the player value`);
        else assert.equal(String(after[o.name]), String(want[o.name]), `${a}->${b}: ${o.name}`);
      }
    }
  }
});

test('no profile names an accessibility option', () => {
  const { profiles } = parseProperties(propsText);
  for (const [name, toks] of profiles) for (const t of toks) assert.ok(!table.accessibility.includes(t.replace(/^!/, '').split('=')[0]), `${name} names ${t}`);
});

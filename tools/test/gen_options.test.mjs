import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseSettings, parseProperties, parseLang, resolveProfile } from '../check_options.mjs';
import { loadRegistry } from '../lib/option_registry.mjs';
import { renderSettings, renderProperties, generateProfiles, missingLangKeys } from '../gen_options.mjs';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const read = rel => fs.readFileSync(path.join(REPO, 'shaders', rel), 'utf8');
const settingsText = read('settings.glsl');
const propsText = read('shaders.properties');
const registry = loadRegistry();

const source = (options, SCREENS = []) => ({ PROFILES: ['LOW', 'HIGH'], GROUPS: [{ comment: 'One', options }], SCREENS });
const opt = (over = {}) => ({ name: 'A', def: '1', values: '0 1 2', ...over });

test('the settings region is rendered from the registry and the rest of the file stays', () => {
  const reg = loadRegistry({
    PROFILES: ['LOW', 'HIGH'],
    SCREENS: [],
    GROUPS: [
      { comment: 'One', options: [opt(), opt({ name: 'B', def: '1.50', values: '0.0 1.50', comment: 'About B.' })] },
      { comment: 'Two', options: [opt({ name: 'C' })] },
    ],
  });
  const before = '// head\n\n// BEGIN generated options\nstale\n// END generated options\n\n#define DERIVED 1\n';
  assert.equal(renderSettings(before, reg), [
    '// head', '', '// BEGIN generated options',
    '// One', '#define A 1 //[0 1 2]', '// About B.', '#define B 1.50 //[0.0 1.50]', '',
    '// Two', '#define C 1 //[0 1 2]',
    '// END generated options', '', '#define DERIVED 1', '',
  ].join('\n'));
  assert.equal(renderSettings(before.replace(/\n/g, '\r\n'), reg).split('\r\n').join('\n'), renderSettings(before, reg));
});

test('rendering needs both markers and no option outside them', () => {
  const reg = loadRegistry(source([opt()]));
  assert.throws(() => renderSettings('#define A 1\n', reg), /marker/);
  assert.throws(() => renderSettings('// BEGIN generated options\n// END generated options\n#define Z 1 //[0 1]\n', reg), /Z .*outside/);
});

test('profile lines name every option except accessibility ones, overrides beat defaults', () => {
  const reg = loadRegistry(source([
    opt({ profiles: { LOW: '0' } }),
    opt({ name: 'CALM', accessibility: true }),
    opt({ name: 'B', profiles: { HIGH: '2' } }),
  ]));
  assert.deepEqual(generateProfiles(reg), { LOW: 'A=0 B=1', HIGH: 'A=1 B=2' });
});

test('profile lines and screens are rendered between the markers', () => {
  const reg = loadRegistry(source([opt({ slider: true }), opt({ name: 'B', hidden: true }), opt({ name: 'C', slider: true, hidden: true })], [
    { name: '', columns: 1, items: ['<profile> <empty>', '[SUB]'] },
    { name: 'SUB', columns: 2, items: ['A <empty>'] },
  ]));
  const before = 'x = 1\n# BEGIN generated menu\nstale\n# END generated menu\ny = 2\n';
  assert.equal(renderProperties(before, reg), [
    'x = 1', '# BEGIN generated menu',
    'profile.LOW = A=1 B=1 C=1', 'profile.HIGH = A=1 B=1 C=1', '',
    'screen.columns = 1', 'screen = <profile> <empty> [SUB]',
    'screen.SUB.columns = 2', 'screen.SUB = A <empty>', '',
    'sliders = A C',
    '# END generated menu', 'y = 2', '',
  ].join('\n'));
  assert.deepEqual(reg.hidden, ['B', 'C']);
  assert.throws(() => renderProperties('x = 1\n', reg), /marker/);
  assert.throws(() => renderProperties(before + 'screen.SUB = A\n', reg), /screen\.SUB .*outside/);
  assert.throws(() => renderProperties('profile.LOW = A=0\n' + before, reg), /profile\.LOW .*outside/);
  assert.throws(() => renderProperties(before + 'sliders = A\n', reg), /sliders .*outside/);
});

test('the registry rejects screen mistakes', () => {
  const bad = (screen, re) => assert.throws(() => loadRegistry(source([opt()], [screen])), re);
  bad({ name: '', columns: 1, items: ['NOPE'] }, /screen main: unknown item NOPE/);
  bad({ name: '', columns: 1, items: ['[NOPE]'] }, /screen main: unknown item \[NOPE\]/);
  bad({ name: 'S', column: 1, items: [] }, /screen S: unknown key column/);
});

test('the skeleton lists the language keys that are missing', () => {
  const reg = loadRegistry(source([
    opt(), opt({ name: 'N' }), opt({ name: 'P', partialLabels: true }),
  ], [{ name: '', columns: 1, items: ['[SUB]'] }, { name: 'SUB', columns: 1, items: ['A'] }]));
  const lang = parseLang('option.A=a\noption.A.comment=t\nvalue.A.0=Off\noption.P=p\noption.P.comment=t\nvalue.P.0=Off\nprofile.LOW=Low\nscreen.SUB=s');
  assert.deepEqual(missingLangKeys(reg, lang), ['profile.HIGH', 'screen.SUB.comment', 'option.N', 'option.N.comment', 'value.A.1', 'value.A.2'].sort());
});

test('the registry rejects mistakes', () => {
  const bad = (options, re) => assert.throws(() => loadRegistry(source(options)), re);
  bad([opt({ sliders: true })], /A: unknown key sliders/);
  bad([opt({ def: 1 })], /A: def must be a string/);
  bad([opt({ def: '3' })], /A: default 3 is not in values/);
  bad([opt({ profiles: { MID: '0' } })], /A: unknown profile MID/);
  bad([opt({ profiles: { LOW: '9' } })], /A: LOW value 9 is not in values/);
  bad([opt(), opt()], /A: declared twice/);
  bad([opt({ accessibility: true, profiles: { LOW: '0' } })], /A: an accessibility option cannot have profile values/);
  bad([{ name: 'A', def: '1' }], /A: values must be a string/);
});

test('settings.glsl matches the registry', () => {
  assert.equal(renderSettings(settingsText, registry), settingsText);
});

test('shaders.properties profiles and screens match the registry', () => {
  assert.equal(renderProperties(propsText, registry), propsText);
});

test('the sliders line holds exactly the options flagged as slider', () => {
  assert.deepEqual([...parseProperties(propsText).sliders].sort(), [...registry.sliders].sort());
});

test('the language file has every key the registry needs', () => {
  assert.deepEqual(missingLangKeys(registry, parseLang(read('lang/en_us.lang'))), []);
});

const { options } = parseSettings(settingsText);

// Iris applies only the options a profile line names. This models that.
function applyProfile(state, name, profiles) {
  const errors = [];
  const resolved = resolveProfile(name, { options, profiles }, errors);
  assert.deepEqual(errors, []);
  const next = { ...state };
  for (const tok of profiles.get(name)) {
    const n = tok.replace(/^!/, '').split('=')[0];
    next[n] = resolved[n];
  }
  return next;
}

test('switching profiles sets every option except accessibility options', () => {
  const { profiles } = parseProperties(propsText);
  const acc = new Set(registry.accessibility);
  const custom = {};
  for (const o of options.values()) custom[o.name] = o.allowed.find(v => v !== o.default) ?? o.default;
  for (const a of registry.profiles) {
    for (const b of registry.profiles) {
      const start = applyProfile(custom, a, profiles);
      const after = applyProfile({ ...start, ...custom }, b, profiles);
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
  assert.ok(registry.accessibility.length > 0);
  for (const [name, toks] of profiles) for (const t of toks) assert.ok(!registry.accessibility.includes(t.replace(/^!/, '').split('=')[0]), `${name} names ${t}`);
});

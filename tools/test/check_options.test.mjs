import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { analyze, lightShadowIssues, parseArgs, parseProperties, tooltipValueMismatches, HIDDEN_OPTIONS, MAX_TITLE, REQUIRED_PROFILES } from '../check_options.mjs';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const settingsText = ['#define SHOWN 1 //[0 1]', '#define SECRET 0 //[0 1]', '#define LOOSE 0 //[0 1]'].join('\n');
const propsText = [
  ...REQUIRED_PROFILES.map(p => `profile.${p.toUpperCase()} = SHOWN=1`),
  'screen.columns = 1', 'screen = SHOWN [SUB]', 'screen.SUB.columns = 2', 'screen.SUB = SHOWN',
].join('\n');
const langText = ['SHOWN', 'SECRET', 'LOOSE'].flatMap(n => [`option.${n}=${n}`, `option.${n}.comment=Does a thing that is not very clear, but this text is long enough. Cost: low.`, `profile.LOW=Low`]).concat(['screen.SUB=Sub']).join('\n');

test('hidden options need no screen, other unplaced options still warn', () => {
  const r = analyze({ settingsText, propsText, langText, ledgerText: null, hidden: ['SECRET'] });
  assert.ok(!r.warnings.some(w => w.includes('SECRET')));
  assert.ok(r.warnings.some(w => w.includes('option LOOSE: not placed on any screen')));
  assert.equal(r.errors.length, 0);
});

test('a hidden option that is placed on a screen warns', () => {
  const r = analyze({ settingsText, propsText, langText, ledgerText: null, hidden: ['SHOWN', 'SECRET'] });
  assert.ok(r.warnings.some(w => w.includes('SHOWN: is in the hidden list but is placed')));
});

test('a hidden name that is not declared warns', () => {
  const r = analyze({ settingsText, propsText, langText, ledgerText: null, hidden: ['NOPE'] });
  assert.ok(r.warnings.some(w => w.includes('hidden list: NOPE')));
});

test('screen columns lines are not screens', () => {
  const p = parseProperties(propsText);
  assert.deepEqual([...p.screens.keys()].sort(), ['', 'SUB']);
  assert.equal(p.columns.get(''), 1);
  assert.equal(p.columns.get('SUB'), 2);
});

test('the cost rule needs a final Cost line and rejects the old impact line', () => {
  const lang = langText.replace('option.SHOWN.comment=Does a thing that is not very clear, but this text is long enough. Cost: low.', 'option.SHOWN.comment=Does a thing. Performance impact: not yet measured.');
  const r = analyze({ settingsText, propsText, langText: lang, ledgerText: null, hidden: ['SECRET'] });
  assert.ok(r.warnings.some(w => w.includes('SHOWN: tooltip does not end with "Cost:')));
  assert.ok(r.warnings.some(w => w.includes('still has a "Performance impact:"')));
});

test('the pack has no errors and no warnings, and the hidden list matches the pack', () => {
  const dir = path.join(REPO, 'shaders');
  const r = analyze({
    settingsText: fs.readFileSync(path.join(dir, 'settings.glsl'), 'utf8'),
    propsText: fs.readFileSync(path.join(dir, 'shaders.properties'), 'utf8'),
    langText: fs.readFileSync(path.join(dir, 'lang', 'en_us.lang'), 'utf8'),
    ledgerText: fs.existsSync(path.join(REPO, 'docs', 'OPTIONS_LEDGER.md')) ? fs.readFileSync(path.join(REPO, 'docs', 'OPTIONS_LEDGER.md'), 'utf8') : null,
  });
  assert.deepEqual(r.errors, []);
  assert.deepEqual(r.warnings, []);
  for (const h of HIDDEN_OPTIONS) assert.ok(r.options.has(h), h);
  for (const o of r.options.values()) assert.ok((r.lang.get(`option.${o.name}`) ?? '').length <= MAX_TITLE, o.name);
});

test('the default look is the balanced preset', () => {
  const dir = path.join(REPO, 'shaders');
  const r = analyze({
    settingsText: fs.readFileSync(path.join(dir, 'settings.glsl'), 'utf8'),
    propsText: fs.readFileSync(path.join(dir, 'shaders.properties'), 'utf8'),
    langText: fs.readFileSync(path.join(dir, 'lang', 'en_us.lang'), 'utf8'),
    ledgerText: null,
  });
  for (const o of r.options.values()) assert.equal(String(r.resolved.balanced[o.name]), String(o.default), o.name);
});

test('a screen title that equals an option title warns', () => {
  const lang = langText.replace('screen.SUB=Sub', 'screen.SUB=SHOWN');
  const r = analyze({ settingsText, propsText, langText: lang, ledgerText: null, hidden: ['SECRET'] });
  assert.ok(r.warnings.some(w => w.includes('screen SUB: title "SHOWN" is also an option title')));
});

test('a screen title over the length limit warns', () => {
  const lang = langText.replace('screen.SUB=Sub', 'screen.SUB=' + 'x'.repeat(MAX_TITLE + 1));
  const r = analyze({ settingsText, propsText, langText: lang, ledgerText: null, hidden: ['SECRET'] });
  assert.ok(r.warnings.some(w => w.includes('screen SUB: title has')));
});

test('Calm Underwater leads the underwater and comfort pages and no value is named Old', () => {
  const r = analyze(packFiles());
  assert.equal(r.screens.get('WATER_UNDER')[0], 'UNDERWATER_COMFORT');
  assert.equal(r.screens.get('COMFORT')[0], 'UNDERWATER_COMFORT');
  for (const o of r.options.values()) {
    if (o.name.startsWith('UNDERWATER_')) continue;
    for (const v of o.allowed) assert.ok(!/^(Old|Original)$/.test(r.lang.get(`value.${o.name}.${v}`) ?? ''), o.name);
  }
});

test('value names are for all values of an option or for none', () => {
  const settings = ['#define AAA 1 //[0 1]', '#define BBB 1 //[0 1]'].join('\n');
  const run = partialLabels => analyze({ settingsText: settings, propsText: '', langText: 'value.AAA.0=Off\nvalue.BBB.0=Off\nvalue.BBB.1=On', ledgerText: null, hidden: [], partialLabels });
  assert.ok(run([]).errors.includes('option AAA: has value names but none for 1 (value.AAA.1=)'));
  assert.ok(!run([]).errors.some(e => e.includes('BBB: has value names')));
  assert.ok(!run(['AAA']).errors.some(e => e.includes('has value names')));
});

test('a language key without its option, value, screen or profile is an error', () => {
  const lang = ['option.NOPE=x', 'option.NOPE.comment=x', 'value.AAA.9=x', 'value.GONE.0=x', 'screen.LOST=x', 'screen.LOST.comment=x', 'screen.OLD=x', 'profile.MID=x',
    'profile.LOW=Low', 'profile.comment=x', 'profile=Preset', 'screen.SUB=Sub'].join('\n');
  const r = analyze({ settingsText: '#define AAA 1 //[0 1]', propsText: 'profile.LOW = AAA=1\nscreen.SUB = AAA', langText: lang, ledgerText: null, hidden: [], staleKeys: ['screen.OLD'] });
  assert.deepEqual(r.errors.filter(e => e.startsWith('language key')).map(e => e.split(' ')[2]),
    ['option.NOPE', 'option.NOPE.comment', 'value.AAA.9', 'value.GONE.0', 'screen.LOST', 'screen.LOST.comment', 'profile.MID']);
});

const packFiles = () => {
  const dir = path.join(REPO, 'shaders');
  return {
    settingsText: fs.readFileSync(path.join(dir, 'settings.glsl'), 'utf8'),
    propsText: fs.readFileSync(path.join(dir, 'shaders.properties'), 'utf8'),
    langText: fs.readFileSync(path.join(dir, 'lang', 'en_us.lang'), 'utf8'),
    ledgerText: null,
  };
};

test('a tooltip that starts a sentence with a value name of another option warns', () => {
  const settings = ['#define AAA 1 //[0 1 2]', '#define BBB 1 //[0 1]'].join('\n');
  const lang = [
    'option.AAA=A', 'option.AAA.comment=High adds ripples. Puddles adds puddles. Cost: low.', 'value.AAA.0=Off', 'value.AAA.1=Puddles', 'value.AAA.2=Puddles and ripples',
    'option.BBB=B', 'option.BBB.comment=Does a thing. Cost: low.', 'value.BBB.0=Off', 'value.BBB.1=High',
  ].join('\n');
  const { options } = analyze({ settingsText: settings, propsText: 'screen = AAA BBB', langText: lang, ledgerText: null, hidden: [] });
  const map = new Map(lang.split('\n').map(l => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]));
  assert.deepEqual(tooltipValueMismatches(options, map), [{ option: 'AAA', word: 'High' }]);
});

test('a slider tooltip must say which end is more', () => {
  const settings = '#define LEVEL 1.0 //[0.5 1.0 1.5]';
  const props = 'sliders = LEVEL\nscreen = LEVEL\nprofile.LOW = LEVEL=1.0';
  const mk = tip => analyze({ settingsText: settings, propsText: props, langText: 'option.LEVEL=Level\noption.LEVEL.comment=' + tip, ledgerText: null, hidden: [] });
  assert.ok(mk('How strong the glow is. Cost: none.').warnings.some(w => w.includes('LEVEL: slider tooltip does not say which end is more')));
  assert.ok(!mk('How strong the glow is. Higher is stronger. Cost: none.').warnings.some(w => w.includes('slider tooltip')));
});

test('the pack tooltips name only values their option has, and every slider names its stronger end', () => {
  const r = analyze(packFiles());
  assert.deepEqual(r.warnings.filter(w => w.includes('is not one of its values') || w.includes('slider tooltip')), []);
  assert.equal(r.lang.get('value.NETHER_ATMOSPHERE.2'), 'Fog and lava glow');
  assert.ok(!/Glowing|Rippled/.test(r.lang.get('option.NETHER_EMBERS.comment') + r.lang.get('option.UNDERWATER_DISTORT.comment')));
});

test('fine tuning and preset switches are hidden, the options stay', () => {
  const r = analyze(packFiles());
  const placed = new Set([...r.screens.values()].flat());
  const hidden = ['HAZE_START', 'CLOUD_SHADOW_STRENGTH', 'CLOUDS_LIFT_TALL', 'WATER_FAR_TEXTURE', 'GLASS_REFLECTIONS', 'UNDERWATER_RIPPLE',
    'UNDERWATER_MIRROR', 'UNDERWATER_CAUSTIC_GAIN', 'END_STARS', 'NETHER_INTENSITY', 'COLORED_LIGHT_QUALITY', 'LIGHT_SHADOWS', 'AO_STRENGTH',
    'VL_TWILIGHT', 'GRADE_SRGB', 'WATER_SAT_NEAR', 'UNDERWATER_VIS', 'COLORED_LIGHT_RANGE', 'GRADE_VIBRANCE', 'MOON_SHADING', 'RAIN_STYLE',
    'END_SKY', 'END_HERO_GLOW', 'END_KEY_LIGHT', 'SHADOW_FADE_START', 'DIMVOL_SMOOTH', 'PROFILE_ID', 'COMPAT_SHADOW_MANUAL_COMPARE'];
  assert.deepEqual([...HIDDEN_OPTIONS].sort(), [...hidden].sort());
  for (const h of hidden) assert.ok(r.options.has(h) && !placed.has(h), h);
});

test('the main page keeps the preset and the six simple controls', () => {
  const r = analyze(packFiles());
  assert.deepEqual(r.screens.get('').filter(t => !t.startsWith('[') && t !== '<empty>'),
    ['<profile>', 'GRADE_EXPOSURE', 'SHADOW_QUALITY', 'REFLECTIONS', 'VL_QUALITY', 'BLOOM_INTENSITY']);
  assert.ok(r.screens.get('').includes('[COLORED_LIGHT]'));
});

test('the open water shading values say what you see', () => {
  const r = analyze(packFiles());
  const names = [0, 1].map(v => r.lang.get(`value.UNDERWATER_MIRROR.${v}`));
  assert.deepEqual(names, ['Flat dark', 'Depth shaded (recommended)']);
});

test('the Lighting and Shadows pages have distinct names and the three water pages say different things', () => {
  const r = analyze(packFiles());
  const titles = ['LIGHTING', 'SHADOWS', 'PICTURE'].map(s => r.lang.get('screen.' + s));
  assert.equal(new Set(titles).size, titles.length);
  assert.ok(!/Shadows/.test(r.lang.get('screen.LIGHTING')));
  const tips = ['WATER', 'WATER_UNDER', 'COMFORT'].map(s => r.lang.get(`screen.${s}.comment`));
  assert.equal(new Set(tips).size, 3);
});

test('stage 2a: the baked options are gone, the merged options exist and the new hidden options are on no screen', () => {
  const r = analyze(packFiles());
  const placed = new Set([...r.screens.values()].flat());
  const baked = ['REFLECT_EDGE_SOFT', 'WATER_SWIRL_CALM', 'HAND_OPAQUE_FIX', 'EYES_GLOW', 'COMPAT_NAN_GUARD', 'NOISE_BLUE_TEXTURE', 'CLOUD_TWILIGHT_BLEND',
    'CLOUD_NIGHT_LOOK', 'CLOUD_CELL_DETAIL', 'SHADOW_BOUNCE', 'SHADE_TINT', 'LIGHT_CONTRAST', 'LOWSUN_FILL', 'SUN_GOLDEN_TINT', 'GRADE_FILM', 'GRADE_DITHER',
    'REFLECT_SKY_FIX', 'GRADE_SHADE', 'SHADOW_FILTER', 'SHADOW_FILTER_TAPS', 'EXPOSURE_BIAS', 'NIGHT_MOON_LIGHT', 'EXPOSURE_NIGHT_GAIN', 'EXPOSURE_FLOOR',
    'CLOUD_DENOISE', 'AA_FXAA', 'TAA_ENABLED'];
  for (const b of baked) assert.ok(!r.options.has(b), b);
  assert.deepEqual([0, 1, 2].map(v => r.lang.get(`value.EDGE_SMOOTHING.${v}`)), ['Off', 'Fast', 'Smooth']);
  assert.deepEqual([0, 1, 2].map(v => r.lang.get(`value.SHADOW_SOFTNESS.${v}`)), ['Sharp', 'Normal', 'Soft']);
  assert.deepEqual(['0.5', '0.75', '1.0', '1.5', '2.0'].map(v => r.lang.get(`value.NIGHT_BRIGHTNESS.${v}`)), ['Very dark', 'Dark', 'Normal', 'Bright', 'Very bright']);
  for (const b of ['HAZE_KEEP_COLOR', 'CLOUD_SUN_TINT', 'CLOUD_SUN_STRENGTH', 'SUNSET_WARMTH', 'GRADE_TOE', 'GRADE_DESAT', 'GRADE_COMPRESS', 'EYES_GLOW_GAIN',
    'EXPOSURE_ADAPT_TIME', 'TAA_BLEND', 'TAA_SHARPEN']) {
    assert.ok(!r.options.has(b), b);
    assert.match(packFiles().settingsText, new RegExp(`^#define ${b} [0-9.]+$`, 'm'), b);
  }
  assert.ok(HIDDEN_OPTIONS.includes('COMPAT_SHADOW_MANUAL_COMPARE') && !placed.has('COMPAT_SHADOW_MANUAL_COMPARE'));
  assert.ok(placed.has('EDGE_SMOOTHING') && placed.has('EXPOSURE_MODE') && placed.has('NIGHT_BRIGHTNESS') && placed.has('SHADOW_SOFTNESS'));
  for (const s of ['PIC_EXPOSURE', 'PIC_AA', 'PIC_COLOR', 'CLOUDS', 'WATER_FAR']) assert.ok(!r.screens.has(s), s);
  assert.ok(!r.screens.get('').includes('COLORED_LIGHT_ENABLE') && r.screens.get('').includes('[COLORED_LIGHT]'));
  assert.ok(r.screens.get('COLORED_LIGHT').includes('COLORED_LIGHT_ENABLE'));
  for (const [name, p] of r.profiles) for (const t of p) assert.ok(r.options.has(t.split('=')[0]), `${name} sets ${t}`);
});

test('light shadow rule: error when the light window exceeds the shadow box, warning inside the margin', () => {
  const on = { COLORED_LIGHT_ENABLE: 1 };
  assert.equal(lightShadowIssues({ ...on, SHADOW_DISTANCE: 64, COLORED_LIGHT_DISTANCE: 96 }).errors.length, 1);
  assert.equal(lightShadowIssues({ ...on, SHADOW_DISTANCE: 64, COLORED_LIGHT_DISTANCE: 64 }).warnings.length, 1);
  assert.equal(lightShadowIssues({ ...on, SHADOW_DISTANCE: 64, COLORED_LIGHT_DISTANCE: 48 }).warnings.length, 1);
  const ok = lightShadowIssues({ ...on, SHADOW_DISTANCE: 128, COLORED_LIGHT_DISTANCE: 48 });
  assert.deepEqual([ok.errors, ok.warnings], [[], []]);
  const off = lightShadowIssues({ COLORED_LIGHT_ENABLE: 0, SHADOW_DISTANCE: 64, COLORED_LIGHT_DISTANCE: 64 });
  assert.deepEqual([off.errors, off.warnings], [[], []]);
});

test('light shadow rule reaches analyze for a profile and lists the selectable bad pairs', () => {
  const s = ['#define COLORED_LIGHT_ENABLE 1 //[0 1]', '#define SHADOW_DISTANCE 128 //[64 128]', '#define COLORED_LIGHT_DISTANCE 48 //[48 64]'].join('\n');
  const p = ['profile.LOW = SHADOW_DISTANCE=64 COLORED_LIGHT_DISTANCE=64', 'profile.LEAN = SHADOW_DISTANCE=128', 'profile.BALANCED = SHADOW_DISTANCE=128', 'profile.HIGH = SHADOW_DISTANCE=128', 'profile.ULTRA = SHADOW_DISTANCE=128', 'screen = COLORED_LIGHT_ENABLE'].join('\n');
  const r = analyze({ settingsText: s, propsText: p, langText: '', ledgerText: null, hidden: [] });
  assert.ok(r.warnings.some(w => w.startsWith('profile low: SHADOW_DISTANCE 64 is below')));
  assert.ok(r.info.some(i => i.includes('(64, 48) (64, 64)')));
});

test('the removed --no-matrix flag is an unknown flag', () => {
  assert.throws(() => parseArgs(['--no-matrix']), /unknown flag/);
  assert.deepEqual(parseArgs(['--strict']), { strict: true });
});

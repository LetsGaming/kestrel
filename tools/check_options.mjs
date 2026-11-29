import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { loadRegistry } from './lib/option_registry.mjs';

// Static check of the option system: settings.glsl, shaders.properties profiles and screens, lang file, options ledger. No GPU needed.
//   node tools/check_options.mjs [--shaders DIR] [--ledger FILE] [--strict] [--quiet]
//   node tools/check_options.mjs --self-test

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const REGISTRY = loadRegistry();
export const REQUIRED_PROFILES = REGISTRY.profiles.map(p => p[0] + p.slice(1).toLowerCase());
export const HIDDEN_OPTIONS = REGISTRY.hidden;
// No screen uses these. Delete them with the next change of the language file.
export const STALE_LANG_KEYS = ['screen.WATER_FAR', 'screen.WATER_FAR.comment'];
export const MAX_TITLE = 22;
export const TIP_LENGTH = { min: 60, max: 165 };

const words = s => String(s).replace(/\(.*?\)/g, ' ').split(/[^A-Za-z]+/).filter(Boolean);

// A tooltip sentence that starts with a capitalised word that is a value name of some other option, but not of this
// option or its own title, names a value that does not exist here (for example "High adds ripples" for Puddles and ripples).
// Sentences that start with an option title (for example "Calm Underwater turns it off") are skipped.
export function tooltipValueMismatches(options, lang) {
  const vocab = new Set();
  const valueNames = o => o.allowed.map(v => lang.get(`value.${o.name}.${v}`)).filter(Boolean);
  for (const o of options.values()) for (const n of valueNames(o)) for (const w of words(n)) if (/^[A-Z]/.test(w)) vocab.add(w);
  const titles = [...options.keys()].map(n => (lang.get(`option.${n}`) ?? '').toLowerCase()).filter(Boolean);
  const out = [];
  for (const o of options.values()) {
    const tip = lang.get(`option.${o.name}.comment`) ?? '';
    const own = new Set([...valueNames(o).flatMap(words), ...words(lang.get(`option.${o.name}`) ?? '')]);
    for (const s of tip.split(/(?<=[.:;])\s+/)) {
      const w = (s.match(/^([A-Z][a-z]+)\b/) ?? [])[1];
      if (!w || !vocab.has(w) || own.has(w)) continue;
      if (titles.some(t => s.toLowerCase().startsWith(t))) continue;
      out.push({ option: o.name, word: w });
    }
  }
  return out;
}

// Values without a name, for an option that names some of its values. Iris shows a raw number for these.
export function unnamedValues(name, values, lang) {
  const missing = values.filter(v => !lang.get(`value.${name}.${v}`));
  return missing.length < values.length ? missing : [];
}

function hasOwner([kind, name, ...rest], { options, screens, profiles }) {
  if (kind === 'option') return options.has(name);
  if (kind === 'value') return !!options.get(name)?.allowed.includes(rest.join('.'));
  if (kind === 'screen') return name === 'comment' || screens.has(name);
  if (kind === 'profile') return name === 'comment' || profiles.has(name);
  return true;
}

export const SLIDER_DIRECTION = /\b(higher|lower|lowest|highest)\b/i;

export const isNum = s => s !== '' && Number.isFinite(Number(s));
export const sameValue = (a, b) => String(a) === String(b) || (isNum(a) && isNum(b) && Number(a) === Number(b));
const inList = (list, v) => list.some(x => sameValue(x, v));
export const slug = s => String(s).replace(/[^A-Za-z0-9]+/g, '_').replace(/^_+|_+$/g, '');

export function parseSettings(text) {
  const options = new Map();
  const dups = [];
  const add = o => { if (options.has(o.name)) dups.push(o.name); else options.set(o.name, o); };
  text.split(/\r?\n/).forEach((raw, i) => {
    const line = i + 1;
    let m = raw.match(/^\s*#\s*define\s+(\w+)\s+(.*?)\s*\/\/\s*\[([^\]]*)\]/);
    if (m) return add({ name: m[1], kind: 'slider', default: m[2], allowed: m[3].trim().split(/\s+/).filter(Boolean), line });
    m = raw.match(/^\s*const\s+\w+\s+(\w+)\s*=\s*([^;]+?)\s*;\s*\/\/\s*\[([^\]]*)\]/);
    if (m) return add({ name: m[1], kind: 'const', default: m[2], allowed: m[3].trim().split(/\s+/).filter(Boolean), line });
    m = raw.match(/^\s*(\/\/)?\s*#\s*define\s+(\w+)\s*(?:\/\/.*)?$/);
    if (m) return add({ name: m[2], kind: 'switch', default: m[1] ? 'false' : 'true', allowed: ['true', 'false'], line });
  });
  return { options, dups };
}

export function parseProperties(text) {
  const joined = [];
  let acc = '';
  for (const raw of text.split(/\r?\n/)) {
    const t = raw.replace(/\s+$/, '');
    if (t.endsWith('\\')) { acc += t.slice(0, -1) + ' '; continue; }
    joined.push(acc + t);
    acc = '';
  }
  if (acc) joined.push(acc);
  const props = new Map();
  for (const l of joined) {
    const s = l.trim();
    if (!s || s.startsWith('#') || s.startsWith('!')) continue;
    const i = s.indexOf('=');
    if (i < 1) continue;
    props.set(s.slice(0, i).trim(), s.slice(i + 1).trim());
  }
  const profiles = new Map(), screens = new Map(), columns = new Map();
  for (const [k, v] of props) {
    const tokens = v.split(/\s+/).filter(Boolean);
    if (k.startsWith('profile.') && k.split('.').length === 2) profiles.set(k.slice(8), tokens);
    else if (k === 'screen') screens.set('', tokens);
    else if (k === 'screen.columns') columns.set('', Number(v));
    else if (k.startsWith('screen.') && k.endsWith('.columns') && k.split('.').length === 3) columns.set(k.split('.')[1], Number(v));
    else if (k.startsWith('screen.') && k.split('.').length === 2) screens.set(k.slice(7), tokens);
  }
  const sliders = (props.get('sliders') ?? '').split(/\s+/).filter(Boolean);
  return { profiles, screens, sliders, columns };
}

export function parseLang(text) {
  const keys = new Map();
  for (const raw of text.replace(/^﻿/, '').split(/\r?\n/)) {
    const s = raw.trim();
    if (!s || s.startsWith('#')) continue;
    const i = s.indexOf('=');
    if (i < 1) continue;
    keys.set(s.slice(0, i).trim(), s.slice(i + 1).trim());
  }
  return keys;
}

export function parseLedger(text) {
  const names = new Set();
  for (const l of text.split(/\r?\n/)) {
    if (!l.trim().startsWith('|')) continue;
    const cell = l.trim().slice(1).split('|')[0].replace(/`/g, '').trim();
    if (/^[A-Za-z_]\w*$/.test(cell) && !/^option$/i.test(cell)) names.add(cell);
  }
  return names;
}

export const defaultsOf = options => {
  const m = {};
  for (const o of options.values()) m[o.name] = o.default;
  return m;
};

// Names of all options that a profile line sets, including those from inherited profiles.
export function namedOptions(name, profiles, seen = new Set()) {
  const out = new Set();
  if (seen.has(name)) return out;
  seen.add(name);
  for (const tok of profiles.get(name) ?? []) {
    if (tok.startsWith('profile.')) for (const n of namedOptions(tok.slice(8), profiles, seen)) out.add(n);
    else out.add(tok.replace(/^!/, '').split('=')[0]);
  }
  return out;
}

// Applies a profile's tokens over the option defaults. Invalid tokens are reported and skipped.
export function resolveProfile(name, ctx, errors, stack = []) {
  const { options, profiles, key } = ctx;
  if (stack.includes(name)) { errors.push(`profile ${name}: inheritance cycle ${[...stack, name].join(' -> ')}`); return {}; }
  const tokens = profiles.get(name);
  if (!tokens) { errors.push(`profile ${stack[stack.length - 1] ?? name}: inherits unknown profile ${name}`); return {}; }
  let map = stack.length ? {} : defaultsOf(options);
  const apply = (opt, val, tok) => {
    const o = options.get(opt);
    if (!o) return errors.push(`profile ${name}: option ${opt} (${tok}) is not declared in settings.glsl`);
    if (!inList(o.allowed, val)) return errors.push(`profile ${name}: ${opt}=${val} is not in the allowed values [${o.allowed.join(' ')}]`);
    map[opt] = o.kind === 'switch' ? String(val === 'true' || val === true) : val;
  };
  for (const tok of tokens) {
    if (tok.startsWith('profile.')) {
      const base = resolveProfile(tok.slice(8), ctx, errors, [...stack, name]);
      map = { ...map, ...base };
    } else if (tok.startsWith('!')) {
      const o = options.get(tok.slice(1));
      if (o && o.kind !== 'switch') errors.push(`profile ${name}: ${tok} negates ${o.name}, which is not a switch`);
      else apply(tok.slice(1), 'false', tok);
    } else if (tok.includes('=')) {
      const i = tok.indexOf('=');
      apply(tok.slice(0, i), tok.slice(i + 1), tok);
    } else {
      const o = options.get(tok);
      if (o && o.kind !== 'switch') errors.push(`profile ${name}: ${tok} is used as a switch but has values [${o.allowed.join(' ')}]`);
      else apply(tok, 'true', tok);
    }
  }
  return stack.length ? map : { ...defaultsOf(options), ...map };
}

// Voxelization runs in the shadow vertex stage (program/shadow.glsl keeps voxels up to COLORED_LIGHT_DISTANCE + 5), so
// the shadow box must hold the light window. The extra chunk (16) is inferred, not measured: it is a warning only.
export const LIGHT_SHADOW_MARGIN = 21;
export function lightShadowIssues(v) {
  const on = Number(v.COLORED_LIGHT_ENABLE ?? 1) !== 0;
  const sd = Number(v.SHADOW_DISTANCE), cd = Number(v.COLORED_LIGHT_DISTANCE);
  if (!on || !Number.isFinite(sd) || !Number.isFinite(cd)) return { errors: [], warnings: [] };
  const errors = [], warnings = [];
  if (cd > sd) errors.push(`COLORED_LIGHT_DISTANCE ${cd} is larger than SHADOW_DISTANCE ${sd}: light voxels beyond the shadow box are dropped`);
  else if (sd < cd + LIGHT_SHADOW_MARGIN) warnings.push(`SHADOW_DISTANCE ${sd} is below COLORED_LIGHT_DISTANCE ${cd} + ${LIGHT_SHADOW_MARGIN}: light holes may appear at the rim of the light window`);
  return { errors, warnings };
}

export function analyze({
  settingsText, propsText, langText, ledgerText, hidden = HIDDEN_OPTIONS, accessibility = null,
  partialLabels = REGISTRY.partialLabels, staleKeys = STALE_LANG_KEYS,
}) {
  const errors = [], warnings = [], info = [];
  const { options, dups } = parseSettings(settingsText);
  const { profiles, screens, sliders, columns } = parseProperties(propsText);
  const lang = parseLang(langText);
  const ledger = ledgerText == null ? null : parseLedger(ledgerText);

  for (const d of dups) warnings.push(`option ${d} is declared more than once in settings.glsl (first declaration used)`);
  if (!options.size) errors.push('settings.glsl declares no options');

  const noLabel = [], noTip = [], noCost = [];
  for (const o of options.values()) {
    if (!lang.get(`option.${o.name}`)) noLabel.push(o.name);
    const tip = lang.get(`option.${o.name}.comment`);
    if (!tip) noTip.push(o.name);
    else {
      if (!/ Cost: (none|low|medium|high).$/.test(tip)) noCost.push(o.name);
      if (/Performance impact:/i.test(tip)) warnings.push(`option ${o.name}: tooltip still has a "Performance impact:" line`);
      if (tip.length < TIP_LENGTH.min) warnings.push(`option ${o.name}: tooltip has ${tip.length} characters (minimum ${TIP_LENGTH.min})`);
      if (tip.length > TIP_LENGTH.max) warnings.push(`option ${o.name}: tooltip has ${tip.length} characters (maximum ${TIP_LENGTH.max})`);
    }
    const title = lang.get(`option.${o.name}`);
    if (title && title.length > MAX_TITLE) warnings.push(`option ${o.name}: title has ${title.length} characters (maximum ${MAX_TITLE})`);
    if (!inList(o.allowed, o.default)) warnings.push(`option ${o.name}: default ${o.default} is not in its allowed values [${o.allowed.join(' ')}]`);
  }
  for (const m of tooltipValueMismatches(options, lang)) warnings.push(`option ${m.option}: tooltip starts a sentence with "${m.word}", which is not one of its values`);
  for (const s of sliders) {
    const tip = lang.get(`option.${s}.comment`);
    if (options.has(s) && tip && !SLIDER_DIRECTION.test(tip)) warnings.push(`option ${s}: slider tooltip does not say which end is more (Higher, Lower, Lowest or Highest)`);
  }
  for (const n of noLabel) errors.push(`option ${n}: missing label (option.${n}=)`);
  for (const n of noTip) errors.push(`option ${n}: missing tooltip (option.${n}.comment=)`);
  for (const n of noCost) warnings.push(`option ${n}: tooltip does not end with "Cost: none|low|medium|high."`);

  for (const o of options.values()) {
    if (partialLabels.includes(o.name)) continue;
    for (const v of unnamedValues(o.name, o.allowed, lang)) errors.push(`option ${o.name}: has value names but none for ${v} (value.${o.name}.${v}=)`);
  }
  for (const key of lang.keys()) {
    const parts = key.split('.');
    if (parts.length > 1 && !staleKeys.includes(key) && !hasOwner(parts, { options, screens, profiles })) errors.push(`language key ${key} has no option, value, screen or profile`);
  }

  const optionTitles = new Set([...options.keys()].map(n => (lang.get(`option.${n}`) ?? '').toLowerCase()).filter(Boolean));
  const placed = new Set();
  let wildcard = false;
  for (const [sn, tokens] of screens) {
    for (const t of tokens) {
      if (t === '*') { wildcard = true; continue; }
      if (t === '<empty>' || t === '<profile>') continue;
      if (t.startsWith('[') && t.endsWith(']')) {
        if (!screens.has(t.slice(1, -1))) warnings.push(`screen ${sn || 'main'}: references missing sub screen ${t}`);
        continue;
      }
      if (!options.has(t)) warnings.push(`screen ${sn || 'main'}: lists ${t}, which is not a declared option`);
      placed.add(t);
    }
    if (sn && !lang.get(`screen.${sn}`)) warnings.push(`screen ${sn}: missing label (screen.${sn}=)`);
    const st = sn && lang.get(`screen.${sn}`);
    if (st && st.length > MAX_TITLE) warnings.push(`screen ${sn}: title has ${st.length} characters (maximum ${MAX_TITLE})`);
    if (st && optionTitles.has(st.toLowerCase())) warnings.push(`screen ${sn}: title "${st}" is also an option title`);
  }
  const hiddenSet = new Set(hidden);
  for (const o of options.values()) {
    if (hiddenSet.has(o.name)) { if (placed.has(o.name)) warnings.push(`option ${o.name}: is in the hidden list but is placed on a screen`); }
    else if (!placed.has(o.name)) warnings.push(`option ${o.name}: not placed on any screen${wildcard ? ' (only the * wildcard would show it)' : ''}`);
  }
  for (const h of hiddenSet) if (!options.has(h)) warnings.push(`hidden list: ${h} is not a declared option`);
  for (const [sn] of columns) if (!screens.has(sn)) warnings.push(`screen ${sn || 'main'}: columns set for a missing screen`);
  for (const s of sliders) if (!options.has(s)) warnings.push(`sliders: ${s} is not a declared option`);

  const have = new Map([...profiles.keys()].map(n => [n.toLowerCase(), n]));
  const resolved = {};
  for (const req of REQUIRED_PROFILES) {
    const real = have.get(req.toLowerCase());
    if (!real) { errors.push(`missing profile ${req} (profile.${req.toUpperCase()})`); continue; }
    if (!lang.get(`profile.${real}`)) warnings.push(`profile ${real}: missing label (profile.${real}=)`);
    const perr = [];
    resolved[req.toLowerCase()] = resolveProfile(real, { options, profiles }, perr);
    errors.push(...[...new Set(perr)]);
    if (accessibility) {
      const named = namedOptions(real, profiles);
      const skip = new Set(accessibility);
      for (const o of options.values()) if (!skip.has(o.name) && !named.has(o.name)) errors.push(`profile ${real}: does not name option ${o.name} (a profile switch would keep the old value)`);
      for (const a of skip) if (named.has(a)) errors.push(`profile ${real}: names accessibility option ${a} (a profile switch must not touch it)`);
    }
  }
  for (const [n] of profiles) if (!REQUIRED_PROFILES.some(r => r.toLowerCase() === n.toLowerCase())) info.push(`extra profile ${n} (not part of the matrix)`);

  const defaults = Object.fromEntries([...options.values()].map(o => [o.name, o.default]));
  for (const [label, vals] of [['defaults', defaults], ...Object.entries(resolved).map(([n, v]) => ['profile ' + n, v])]) {
    const iss = lightShadowIssues(vals);
    errors.push(...iss.errors.map(e => label + ': ' + e));
    warnings.push(...iss.warnings.map(e => label + ': ' + e));
  }
  const sdo = options.get('SHADOW_DISTANCE'), cdo = options.get('COLORED_LIGHT_DISTANCE');
  if (sdo && cdo) {
    const bad = [];
    for (const sd of sdo.allowed) for (const cd of cdo.allowed) {
      const iss = lightShadowIssues({ SHADOW_DISTANCE: sd, COLORED_LIGHT_DISTANCE: cd });
      if (iss.errors.length || iss.warnings.length) bad.push(`(${sd}, ${cd})`);
    }
    if (bad.length) info.push(`menu allows SHADOW_DISTANCE and COLORED_LIGHT_DISTANCE pairs that hit the light shadow rule: ${bad.join(' ')}`);
  }

  if (ledger != null) for (const o of options.values()) if (!ledger.has(o.name)) warnings.push(`option ${o.name}: no row in docs/OPTIONS_LEDGER.md`);

  return { options, profiles, screens, lang, resolved, errors, warnings, info };
}

export function formatReport(r, { quiet = false } = {}) {
  const out = [];
  out.push(`Options: ${r.options.size} (${[...r.options.values()].filter(o => o.kind === 'switch').length} switches, ${[...r.options.values()].filter(o => o.kind !== 'switch').length} with value lists)`);
  if (!quiet) for (const o of r.options.values()) out.push(`  ${o.name.padEnd(34)} ${o.kind.padEnd(6)} default=${o.default}  allowed=[${o.allowed.join(' ')}]`);
  out.push('Profiles (resolved option counts):');
  for (const p of REQUIRED_PROFILES) {
    const m = r.resolved[p.toLowerCase()];
    if (!m) { out.push(`  ${p.padEnd(9)} MISSING`); continue; }
    const diff = Object.keys(m).filter(k => r.options.get(k) && !sameValue(m[k], r.options.get(k).default)).length;
    out.push(`  ${p.padEnd(9)} ${Object.keys(m).length} options, ${diff} differ from the settings.glsl defaults`);
  }
  for (const i of r.info) out.push(`INFO    ${i}`);
  for (const w of r.warnings) out.push(`WARNING ${w}`);
  for (const e of r.errors) out.push(`ERROR   ${e}`);
  out.push(`Result: ${r.errors.length} error(s), ${r.warnings.length} warning(s)`);
  return out.join('\n');
}

export function loadInputs(dir, ledgerPath) {
  const files = { settings: path.join(dir, 'settings.glsl'), props: path.join(dir, 'shaders.properties'), lang: path.join(dir, 'lang', 'en_us.lang') };
  const missing = Object.entries(files).filter(([, f]) => !fs.existsSync(f));
  if (missing.length) return { missing: missing.map(([, f]) => f) };
  return {
    settingsText: fs.readFileSync(files.settings, 'utf8'),
    propsText: fs.readFileSync(files.props, 'utf8'),
    langText: fs.readFileSync(files.lang, 'utf8'),
    ledgerText: fs.existsSync(ledgerPath) ? fs.readFileSync(ledgerPath, 'utf8') : null,
  };
}

function selfTest() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'kestrel_opts_'));
  try {
    fs.mkdirSync(path.join(dir, 'lang'));
    fs.writeFileSync(path.join(dir, 'settings.glsl'), [
      '#define SHADOW_DISTANCE 128 // [48 80 96 128]',
      '#define COLORED_LIGHTING',
      '//#define STARS',
      '#define BLOOM_STRENGTH 1.0 // [0.5 1.0 1.5]',
      '#define NO_LABEL_OPT 1 // [0 1]',
      'const int shadowMapResolution = 1536; // [1024 1536 2048]',
      '#define PLAIN_MACRO 5',
    ].join('\n'));
    fs.writeFileSync(path.join(dir, 'shaders.properties'), [
      'profile.BALANCED =',
      'profile.LOW = profile.BALANCED !COLORED_LIGHTING SHADOW_DISTANCE=48 \\',
      '  STARS',
      'profile.LEAN = profile.LOW COLORED_LIGHTING',
      'profile.HIGH = profile.BALANCED BLOOM_STRENGTH=1.5',
      'profile.ULTRA = profile.BALANCED SHADOW_DISTANCE=999',
      ...REGISTRY.profiles.filter(p => !['LOW', 'LEAN', 'BALANCED', 'HIGH', 'ULTRA'].includes(p)).map(p => `profile.${p} = profile.BALANCED`),
      'screen = SHADOW_DISTANCE COLORED_LIGHTING STARS BLOOM_STRENGTH shadowMapResolution',
      'sliders = SHADOW_DISTANCE BLOOM_STRENGTH',
    ].join('\n'));
    const lang = ['SHADOW_DISTANCE', 'COLORED_LIGHTING', 'STARS', 'BLOOM_STRENGTH', 'shadowMapResolution'].flatMap(n => [`option.${n}=${n}`, `option.${n}.comment=Tip. Cost: low.`]);
    fs.writeFileSync(path.join(dir, 'lang', 'en_us.lang'), lang.join('\n'));
    const inp = loadInputs(dir, path.join(dir, 'none.md'));
    const r = analyze(inp);
    const has = (list, s) => assert.ok(list.some(x => x.includes(s)), `expected "${s}" in:\n${list.join('\n')}`);
    assert.equal(r.options.size, 6);
    assert.equal(r.options.get('SHADOW_DISTANCE').default, '128');
    assert.deepEqual(r.options.get('COLORED_LIGHTING').allowed, ['true', 'false']);
    assert.equal(r.options.get('STARS').default, 'false');
    assert.equal(r.options.get('shadowMapResolution').kind, 'const');
    assert.ok(!r.options.has('PLAIN_MACRO'));
    has(r.errors, 'option NO_LABEL_OPT: missing label');
    has(r.errors, 'option NO_LABEL_OPT: missing tooltip');
    has(r.errors, 'ULTRA: SHADOW_DISTANCE=999 is not in the allowed values');
    has(r.warnings, 'option NO_LABEL_OPT: not placed on any screen');
    assert.equal(r.errors.length, 3);
    const low = r.resolved.low, lean = r.resolved.lean;
    assert.equal(low.COLORED_LIGHTING, 'false');
    assert.equal(low.SHADOW_DISTANCE, '48');
    assert.equal(low.STARS, 'true');
    assert.equal(lean.COLORED_LIGHTING, 'true');
    assert.equal(lean.SHADOW_DISTANCE, '48');
    assert.equal(r.resolved.balanced.SHADOW_DISTANCE, '128');
    assert.equal(Object.keys(low).length, 6);

    const ledger = parseLedger('| Option (define) | Group |\n|---|---|\n| `STARS` | Sky |\n');
    assert.ok(ledger.has('STARS') && ledger.size === 1);

    console.log(`self-test ok (${r.errors.length} expected errors, ${r.warnings.length} warnings)`);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

const KNOWN = {
  value: ['shaders', 'ledger'],
  bool: ['no-matrix', 'strict', 'quiet', 'self-test'],
};
export function parseArgs(argv) {
  const a = {};
  for (let i = 0; i < argv.length; i++) {
    const t = argv[i];
    if (!t.startsWith('--')) throw new Error(`unexpected argument ${t}`);
    const k = t.slice(2);
    if (KNOWN.bool.includes(k)) a[k] = true;
    else if (KNOWN.value.includes(k)) {
      if (i + 1 >= argv.length || argv[i + 1].startsWith('--')) throw new Error(`--${k} needs a value`);
      a[k] = argv[++i];
    } else throw new Error(`unknown flag ${t}`);
  }
  if (a['self-test'] && Object.keys(a).some(k => KNOWN.value.includes(k))) throw new Error('--self-test takes no other flags');
  return a;
}

async function main() {
  const a = parseArgs(process.argv.slice(2));
  if (a['self-test']) return selfTest();
  const shadersDir = path.resolve(a.shaders ?? path.join(REPO, 'shaders'));
  const ledgerPath = path.resolve(a.ledger ?? path.join(REPO, 'docs', 'OPTIONS_LEDGER.md'));
  const inp = loadInputs(shadersDir, ledgerPath);
  if (inp.missing) {
    console.error('ERROR required pack files not found:\n  ' + inp.missing.join('\n  '));
    process.exitCode = 2;
    return;
  }
  const r = analyze({ ...inp, accessibility: REGISTRY.accessibility });
  console.log(formatReport(r, { quiet: a.quiet }));
  if (r.errors.length || (a.strict && r.warnings.length)) process.exitCode = 1;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch(e => { console.error('ERROR ' + e.message); process.exit(1); });
}

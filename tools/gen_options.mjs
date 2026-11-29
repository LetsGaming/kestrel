import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseLang, unnamedValues } from './check_options.mjs';
import { loadRegistry, profileValue, tokensOf } from './lib/option_registry.mjs';

// Writes the generated parts of the pack from tools/options.mjs.
//   node tools/gen_options.mjs --write      rewrite shaders/settings.glsl and the menu in shaders.properties
//   node tools/gen_options.mjs --check      exit 1 if a generated part differs from the registry
//   node tools/gen_options.mjs --skeleton   print the language keys that are missing in en_us.lang

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SETTINGS = path.join(REPO, 'shaders', 'settings.glsl');
const PROPS = path.join(REPO, 'shaders', 'shaders.properties');
const LANG = path.join(REPO, 'shaders', 'lang', 'en_us.lang');
const BEGIN = '// BEGIN generated options';
const END = '// END generated options';
const MENU_BEGIN = '# BEGIN generated menu';
const MENU_END = '# END generated menu';
const MENU_LINE = /^\s*(profile\.\w+|screen(?:\.\w+)*|sliders)\s*=/;
const OPTION_LINE = /^\s*#\s*define\s+(\w+)\s+.*\/\/\s*\[/;

const eolOf = text => (text.includes('\r\n') ? '\r\n' : '\n');

function optionLines(registry) {
  const out = [];
  for (const [i, group] of registry.groups.entries()) {
    if (i) out.push('');
    out.push(`// ${group.comment}`);
    for (const o of group.options) {
      if (o.comment) out.push(`// ${o.comment}`);
      out.push(`#define ${o.name} ${o.def} //[${o.values}]`);
    }
  }
  return out;
}

// Replaces the lines between two marker lines. A line outside them that matches `generated` is a hand-written copy of
// something the registry owns.
function renderRegion(text, { file, begin, end, generated, lines }) {
  const src = text.split(/\r?\n/);
  const from = src.indexOf(begin), to = src.indexOf(end);
  if (from < 0 || to < from) throw new Error(`${file}: marker lines "${begin}" and "${end}" are missing`);
  const head = src.slice(0, from + 1), tail = src.slice(to);
  for (const l of [...head, ...tail]) {
    const m = l.match(generated);
    if (m) throw new Error(`${file}: ${m[1]} is declared outside the generated region, move it to tools/options.mjs`);
  }
  return [...head, ...lines, ...tail].join(eolOf(text));
}

export function renderSettings(text, registry) {
  return renderRegion(text, { file: 'settings.glsl', begin: BEGIN, end: END, generated: OPTION_LINE, lines: optionLines(registry) });
}

// Returns { PROFILE_NAME: 'tokens...' }. A line names every option except the accessibility ones, so a profile switch
// sets all of them.
export function generateProfiles(registry) {
  return Object.fromEntries(registry.profiles.map(p => [
    p, registry.options.filter(o => !o.accessibility).map(o => `${o.name}=${profileValue(o, p)}`).join(' '),
  ]));
}

function menuLines(registry) {
  const out = Object.entries(generateProfiles(registry)).map(([name, tokens]) => `profile.${name} = ${tokens}`);
  out.push('');
  for (const screen of registry.screens) {
    const key = screen.name ? `screen.${screen.name}` : 'screen';
    out.push(`${key}.columns = ${screen.columns}`, `${key} = ${tokensOf(screen).join(' ')}`);
  }
  out.push('', `sliders = ${registry.sliders.join(' ')}`);
  return out;
}

export function renderProperties(text, registry) {
  return renderRegion(text, { file: 'shaders.properties', begin: MENU_BEGIN, end: MENU_END, generated: MENU_LINE, lines: menuLines(registry) });
}

export function missingLangKeys(registry, lang) {
  const keys = registry.profiles.map(p => `profile.${p}`);
  for (const { name } of registry.screens) if (name) keys.push(`screen.${name}`, `screen.${name}.comment`);
  for (const o of registry.options) {
    keys.push(`option.${o.name}`, `option.${o.name}.comment`);
    if (!o.partialLabels) keys.push(...unnamedValues(o.name, o.values.split(' '), lang).map(v => `value.${o.name}.${v}`));
  }
  return keys.filter(k => !lang.get(k)).sort();
}

function main() {
  const [mode] = process.argv.slice(2);
  if (!['--write', '--check', '--skeleton'].includes(mode)) {
    console.error('usage: node tools/gen_options.mjs --write | --check | --skeleton');
    process.exit(2);
  }
  const registry = loadRegistry();
  if (mode === '--skeleton') {
    for (const key of missingLangKeys(registry, parseLang(fs.readFileSync(LANG, 'utf8')))) console.log(`${key}=`);
    return;
  }
  const outputs = [
    [SETTINGS, text => renderSettings(text, registry)],
    [PROPS, text => renderProperties(text, registry)],
  ];
  const stale = [];
  for (const [file, render] of outputs) {
    const now = fs.readFileSync(file, 'utf8');
    const want = render(now);
    if (want === now) continue;
    stale.push(path.relative(REPO, file));
    if (mode === '--write') fs.writeFileSync(file, want);
  }
  if (mode === '--write') console.log(stale.length ? `written: ${stale.join(', ')}` : 'nothing to write');
  else if (stale.length) {
    console.error(`out of date: ${stale.join(', ')}. Run: node tools/gen_options.mjs --write`);
    process.exit(1);
  } else console.log('generated files match tools/options.mjs');
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();

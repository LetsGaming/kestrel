import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadRegistry } from './lib/option_registry.mjs';

// Writes the generated parts of the pack from tools/options.mjs.
//   node tools/gen_options.mjs --write   rewrite shaders/settings.glsl and the profile lines
//   node tools/gen_options.mjs --check   exit 1 if a generated part differs from the registry

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SETTINGS = path.join(REPO, 'shaders', 'settings.glsl');
const PROPS = path.join(REPO, 'shaders', 'shaders.properties');
const BEGIN = '// BEGIN generated options';
const END = '// END generated options';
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

export function renderSettings(text, registry) {
  const lines = text.split(/\r?\n/);
  const begin = lines.indexOf(BEGIN), end = lines.indexOf(END);
  if (begin < 0 || end < begin) throw new Error(`settings.glsl: marker lines "${BEGIN}" and "${END}" are missing`);
  const head = lines.slice(0, begin + 1), tail = lines.slice(end);
  for (const l of [...head, ...tail]) {
    const m = l.match(OPTION_LINE);
    if (m) throw new Error(`settings.glsl: option ${m[1]} is declared outside the generated region, move it to tools/options.mjs`);
  }
  return [...head, ...optionLines(registry), ...tail].join(eolOf(text));
}

// Returns { PROFILE_NAME: 'tokens...' }. A line names every option except the accessibility ones, so a profile switch
// sets all of them.
export function generateProfiles(registry) {
  return Object.fromEntries(registry.profiles.map(p => [
    p, registry.options.filter(o => !o.accessibility).map(o => `${o.name}=${o.profiles?.[p] ?? o.def}`).join(' '),
  ]));
}

export function rewriteProperties(propsText, lines) {
  const seen = new Set();
  const out = propsText.split(/\r?\n/).map(l => {
    const m = l.match(/^profile\.([A-Z]+)\s*=/);
    if (!m || !(m[1] in lines)) return l;
    seen.add(m[1]);
    return `profile.${m[1]} = ${lines[m[1]]}`;
  });
  for (const n of Object.keys(lines)) if (!seen.has(n)) throw new Error(`profile.${n} line missing in shaders.properties`);
  return out.join(eolOf(propsText));
}

function main() {
  const [mode] = process.argv.slice(2);
  if (mode !== '--write' && mode !== '--check') {
    console.error('usage: node tools/gen_options.mjs --write | --check');
    process.exit(2);
  }
  const registry = loadRegistry();
  const outputs = [
    [SETTINGS, text => renderSettings(text, registry)],
    [PROPS, text => rewriteProperties(text, generateProfiles(registry))],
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

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseSettings, parseProperties, resolveProfile } from './check_options.mjs';

// One source of truth for the five profile lines in shaders/shaders.properties.
//   node tools/gen_profiles.mjs            print the generated lines
//   node tools/gen_profiles.mjs --check    exit 1 if shaders.properties differs from the generated lines
//   node tools/gen_profiles.mjs --write    rewrite the profile lines in shaders.properties
//   node tools/gen_profiles.mjs --migrate  rebuild the table overrides from the current profile lines
// Every profile line names every option except the accessibility options, so a profile switch sets all of them.
// A value in the table beats the settings.glsl default.

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const TABLE_FILE = path.join(REPO, 'tools', 'profiles.table.json');
export const PROFILE_NAMES = ['LOW', 'LEAN', 'BALANCED', 'HIGH', 'ULTRA'];

export function readTable(file = TABLE_FILE) {
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

const token = (o, v) => {
  if (o.kind === 'switch') return v === 'true' ? o.name : `!${o.name}`;
  return `${o.name}=${v}`;
};

// Returns { PROFILE_NAME: 'tokens...' } for all five profiles.
export function generateProfiles(options, table) {
  const skip = new Set(table.accessibility);
  const out = {};
  for (const [i, name] of PROFILE_NAMES.entries()) {
    const over = table.overrides[name] ?? {};
    const toks = [];
    for (const o of options.values()) {
      if (skip.has(o.name)) continue;
      let v = o.name === 'PROFILE_ID' ? String(i) : (o.name in over ? over[o.name] : o.default);
      if (o.kind === 'switch') v = String(v === true || v === 'true');
      toks.push(token(o, v));
    }
    out[name] = toks.join(' ');
  }
  return out;
}

export function rewriteProperties(propsText, lines) {
  const eol = propsText.includes('\r\n') ? '\r\n' : '\n';
  const src = propsText.split(/\r?\n/);
  const outLines = [];
  const seen = new Set();
  for (const l of src) {
    const m = l.match(/^profile\.([A-Z]+)\s*=/);
    if (m && m[1] in lines) {
      outLines.push(`profile.${m[1]} = ${lines[m[1]]}`);
      seen.add(m[1]);
    } else outLines.push(l);
  }
  for (const n of PROFILE_NAMES) if (!seen.has(n)) throw new Error(`profile.${n} line missing in shaders.properties`);
  return outLines.join(eol);
}

// Differences from the settings.glsl defaults in the current profile lines.
export function migrateOverrides(options, propsText) {
  const { profiles } = parseProperties(propsText);
  const overrides = {};
  for (const name of PROFILE_NAMES) {
    const errors = [];
    const map = resolveProfile(name, { options, profiles }, errors);
    if (errors.length) throw new Error(errors.join('\n'));
    overrides[name] = {};
    for (const o of options.values()) {
      if (o.name === 'PROFILE_ID') continue;
      if (String(map[o.name]) !== String(o.default)) overrides[name][o.name] = map[o.name];
    }
  }
  return overrides;
}

function main() {
  const args = process.argv.slice(2);
  const settingsFile = path.join(REPO, 'shaders', 'settings.glsl');
  const propsFile = path.join(REPO, 'shaders', 'shaders.properties');
  const { options } = parseSettings(fs.readFileSync(settingsFile, 'utf8'));
  const propsText = fs.readFileSync(propsFile, 'utf8');
  if (args.includes('--migrate')) {
    const table = fs.existsSync(TABLE_FILE) ? readTable() : { accessibility: ['UNDERWATER_COMFORT'] };
    table.overrides = migrateOverrides(options, propsText);
    fs.writeFileSync(TABLE_FILE, JSON.stringify(table, null, 2) + '\n');
    console.log(`table written: ${TABLE_FILE}`);
    return;
  }
  const lines = generateProfiles(options, readTable());
  if (args.includes('--write')) {
    fs.writeFileSync(propsFile, rewriteProperties(propsText, lines));
    console.log('profile lines written');
  } else if (args.includes('--check')) {
    const now = rewriteProperties(propsText, lines);
    if (now !== propsText) {
      console.error('shaders.properties profile lines are out of date. Run: node tools/gen_profiles.mjs --write');
      process.exit(1);
    }
    console.log('profile lines match the table');
  } else {
    for (const n of PROFILE_NAMES) console.log(`profile.${n} = ${lines[n]}`);
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();

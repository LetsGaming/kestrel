import * as DATA from '../options.mjs';

// Checks tools/options.mjs and derives the lists that the tools need from it.

const OPTION_KEYS = new Set(['name', 'def', 'values', 'profiles', 'slider', 'hidden', 'accessibility', 'partialLabels', 'comment']);
const SCREEN_KEYS = new Set(['name', 'columns', 'items']);

export const profileValue = (option, profile) => option.profiles?.[profile] ?? option.def;
export const tokensOf = screen => screen.items.join(' ').split(' ').filter(Boolean);

function checkOption(o, profiles) {
  const fail = msg => { throw new Error(`tools/options.mjs: ${o.name}: ${msg}`); };
  for (const k of Object.keys(o)) if (!OPTION_KEYS.has(k)) fail(`unknown key ${k}`);
  for (const k of ['name', 'def', 'values']) if (typeof o[k] !== 'string') fail(`${k} must be a string`);
  const values = o.values.split(' ');
  if (!values.includes(o.def)) fail(`default ${o.def} is not in values`);
  for (const [p, v] of Object.entries(o.profiles ?? {})) {
    if (!profiles.includes(p)) fail(`unknown profile ${p}`);
    if (!values.includes(v)) fail(`${p} value ${v} is not in values`);
  }
  if (o.accessibility && o.profiles) fail('an accessibility option cannot have profile values');
}

function checkScreen(screen, optionNames, screenNames) {
  const fail = msg => { throw new Error(`tools/options.mjs: screen ${screen.name || 'main'}: ${msg}`); };
  for (const k of Object.keys(screen)) if (!SCREEN_KEYS.has(k)) fail(`unknown key ${k}`);
  for (const t of tokensOf(screen)) {
    const sub = t.match(/^\[(\w+)\]$/);
    const known = sub ? screenNames.has(sub[1]) : t === '<profile>' || t === '<empty>' || optionNames.has(t);
    if (!known) fail(`unknown item ${t}`);
  }
}

export function loadRegistry(source = DATA) {
  const { PROFILES: profiles, GROUPS: groups, SCREENS: screens } = source;
  const options = groups.flatMap(g => g.options);
  const seen = new Set();
  for (const o of options) {
    checkOption(o, profiles);
    if (seen.has(o.name)) throw new Error(`tools/options.mjs: ${o.name}: declared twice`);
    seen.add(o.name);
  }
  const screenNames = new Set(screens.map(s => s.name));
  for (const s of screens) checkScreen(s, seen, screenNames);
  const flagged = flag => options.filter(o => o[flag]).map(o => o.name);
  return {
    profiles, groups, options, screens,
    sliders: flagged('slider'), hidden: flagged('hidden'), accessibility: flagged('accessibility'), partialLabels: flagged('partialLabels'),
  };
}

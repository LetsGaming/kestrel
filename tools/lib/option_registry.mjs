import * as DATA from '../options.mjs';

// Checks tools/options.mjs and derives the lists that the tools need from it.

const OPTION_KEYS = new Set(['name', 'def', 'values', 'profiles', 'accessibility', 'comment']);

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

export function loadRegistry(source = DATA) {
  const { PROFILES: profiles, GROUPS: groups } = source;
  const options = groups.flatMap(g => g.options);
  const seen = new Set();
  for (const o of options) {
    checkOption(o, profiles);
    if (seen.has(o.name)) throw new Error(`tools/options.mjs: ${o.name}: declared twice`);
    seen.add(o.name);
  }
  const flagged = flag => options.filter(o => o[flag]).map(o => o.name);
  return { profiles, groups, options, accessibility: flagged('accessibility') };
}

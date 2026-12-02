import fs from 'node:fs';
import path from 'node:path';

// Option settings the tools compile and compare: the defaults, every preset, and with `full` every other value of every option.

// settings.glsl with the given options set. A name that settings.glsl does not define is left out.
export function applySets(text, sets) {
  let out = text;
  for (const [name, value] of Object.entries(sets)) {
    const re = new RegExp(String.raw`^(\s*#\s*define\s+${name}\s+)(\S+)`, 'm');
    if (re.test(out)) out = out.replace(re, (_, head) => head + value);
  }
  return out;
}

export function profileSets(props, name) {
  const line = props.replace(/\\\r?\n/g, ' ').split(/\r?\n/).find(l => l.startsWith(`profile.${name} =`) || l.startsWith(`profile.${name}=`));
  const sets = {};
  for (const token of line.slice(line.indexOf('=') + 1).trim().split(/\s+/)) {
    const [key, value] = token.split(/[=:]/);
    if (value !== undefined) sets[key] = value;
  }
  return sets;
}

// fast: the defaults and the presets. full: also every non default value of every option, on its own.
export function configurations(root, tier) {
  const props = fs.readFileSync(path.join(root, 'shaders', 'shaders.properties'), 'utf8');
  const list = [{ name: 'defaults', sets: {} }];
  for (const m of props.matchAll(/^profile\.(\w+)\s*=/gm)) {
    list.push({ name: `profile ${m[1]}`, sets: profileSets(props, m[1]) });
  }
  if (tier !== 'full') return list;
  const settings = fs.readFileSync(path.join(root, 'shaders', 'settings.glsl'), 'utf8');
  for (const m of settings.matchAll(/^\s*#define\s+(\w+)\s+(\S+)\s*\/\/\s*\[([^\]]*)\]/gm)) {
    const [, name, def, choices] = m;
    for (const value of choices.trim().split(/\s+/)) {
      if (value !== def) list.push({ name: `${name}=${value}`, sets: { [name]: value }, option: name });
    }
  }
  return list;
}

// defaults: the defaults only. presets: the defaults and every preset. sweep: also every other value of every option.
export function configurationsFor(mode, root) {
  if (mode === 'defaults') return [{ name: 'defaults', sets: {} }];
  if (mode === 'presets') return configurations(root, 'fast');
  if (mode === 'sweep') return configurations(root, 'full');
  throw new Error(`--configs needs defaults|presets|sweep, not ${mode}`);
}

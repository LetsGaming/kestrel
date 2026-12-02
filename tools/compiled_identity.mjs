import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { walk, preprocess, findBinary } from './check_glsl.mjs';
import { voxyHeader } from './check_voxy.mjs';
import { canonicalSpirv } from './lib/spirv_canon.mjs';
import { packMetadata, programMetadata, diffMetadata } from './lib/pack_meta.mjs';

// Proves that two pack trees build the same programs (no GPU). Each program is compiled to optimised SPIR-V and compared
// after renaming, so extracting or moving code passes while a changed value fails. Render targets, buffer directives,
// properties files and the option list are compared as well.
//   node tools/compiled_identity.mjs --a DIR --b DIR [--set N=V,..] [--tier fast|full] [--show N] [--no-meta]
// DIR is a repo root (it holds shaders/). Exit code 0 when nothing differs, 1 otherwise, 2 on a setup problem.
const STAGES = { '.vsh': 'vert', '.fsh': 'frag', '.gsh': 'geom', '.csh': 'comp' };
const DIMS = ['world0', 'world-1', 'world1'];
const VOXY = ['voxy_opaque.glsl', 'voxy_translucent.glsl'];
const EXTRA_MACROS = { gbuffers_hand: ['#define MC_RENDER_STAGE_HAND_SOLID 1', '#define MC_RENDER_STAGE_HAND_TRANSLUCENT 2'] };

export function treeOf(root, sets) {
  const tree = new Map();
  for (const f of walk(path.join(root, 'shaders'))) tree.set(f.rel, f.full);
  const overrides = new Map();
  if (Object.keys(sets).length && tree.has('settings.glsl')) {
    let text = fs.readFileSync(tree.get('settings.glsl'), 'utf8');
    for (const [name, value] of Object.entries(sets)) {
      const re = new RegExp(String.raw`^(\s*#\s*define\s+${name}\s+)(\S+)`, 'm');
      if (re.test(text)) text = text.replace(re, (_, head) => head + value);
    }
    overrides.set('settings.glsl', text);
  }
  return { root, tree, overrides };
}

export function programsOf({ tree }) {
  return [...tree.keys()].filter(rel => {
    const [dim, name, ...rest] = rel.split('/');
    return DIMS.includes(dim) && !rest.length && name && (STAGES[path.extname(name)] || VOXY.includes(name));
  }).sort();
}

function sourceOf(pack, rel, tmp) {
  let tree = pack.tree;
  if (pack.overrides.size) {
    tree = new Map(tree);
    for (const [name, text] of pack.overrides) {
      const file = path.join(tmp, crypto.createHash('sha1').update(text).digest('hex') + '.glsl');
      if (!fs.existsSync(file)) fs.writeFileSync(file, text);
      tree.set(name, file);
    }
  }
  const name = path.posix.basename(rel);
  const voxy = VOXY.includes(name);
  let { source } = preprocess(rel, tree);
  const header = [];
  if (voxy) header.push(voxyHeader(rel.split('/')[0], { shaders: path.join(pack.root, 'shaders'), opaqueInputs: true }));
  for (const [prefix, macros] of Object.entries(EXTRA_MACROS)) if (name.startsWith(prefix)) header.push(...macros);
  if (header.length) {
    const nl = source.indexOf('\n');
    source = source.slice(0, nl + 1) + header.join('\n') + '\n' + source.slice(nl + 1);
  }
  return { source, stage: voxy ? 'frag' : STAGES[path.extname(name)] };
}

function glslang(bin, args, input) {
  return new Promise(resolve => {
    const p = spawn(bin, args, { windowsHide: true });
    let out = '';
    p.stdout.on('data', d => (out += d));
    p.stderr.on('data', d => (out += d));
    p.on('error', e => resolve({ code: -1, out: String(e) }));
    p.on('close', code => resolve({ code, out }));
    p.stdin.on('error', () => {});
    p.stdin.end(input);
  });
}

const compile = (bin, { source, stage }) =>
  glslang(bin, ['-G', '-Os', '--spirv-dis', '--amb', '--aml', '--stdin', '-S', stage, '-o', os.devNull], source);

async function pool(items, jobs, fn) {
  const out = new Array(items.length);
  let i = 0;
  await Promise.all(Array.from({ length: Math.min(jobs, items.length || 1) }, async () => {
    while (i < items.length) { const k = i++; out[k] = await fn(items[k]); }
  }));
  return out;
}

// Compares one configuration. only restricts the program list; cache holds results of identical source pairs.
export async function compareTrees({ a, b, sets = {}, jobs = os.cpus().length, bin = findBinary(), meta = true, only = null, cache = new Map() }) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'kx_ident_'));
  try {
    const pa = treeOf(a, sets), pb = treeOf(b, sets);
    const progs = [...new Set([...programsOf(pa), ...programsOf(pb)])].filter(r => !only || only(r)).sort();
    const metaA = [], metaB = [];
    const results = await pool(progs, jobs, async rel => {
      if (!pa.tree.has(rel) || !pb.tree.has(rel)) return { rel, state: 'differ', why: pa.tree.has(rel) ? 'removed' : 'added' };
      let sa, sb;
      try {
        sa = sourceOf(pa, rel, tmp);
        sb = sourceOf(pb, rel, tmp);
      } catch (e) {
        return { rel, state: 'failed', why: e.message };
      }
      if (meta) {
        metaA.push(await programMetadata(rel, sa, bin, glslang));
        metaB.push(await programMetadata(rel, sb, bin, glslang));
      }
      const key = crypto.createHash('sha1').update(sa.stage).update(sa.source).update('\0').update(sb.source).digest('hex');
      if (!cache.has(key)) {
        cache.set(key, (async () => {
          const first = compile(bin, sa);
          const [x, y] = await Promise.all([first, sa.source === sb.source ? first : compile(bin, sb)]);
          if (x.code !== 0 || y.code !== 0) {
            const bad = x.code !== 0 ? x : y;
            return { state: 'failed', why: bad.out.split(/\r?\n/).filter(l => l.startsWith('ERROR')).slice(0, 3).join(' / ') };
          }
          const cx = canonicalSpirv(x.out), cy = canonicalSpirv(y.out);
          return cx === cy ? { state: 'same' } : { state: 'differ', why: 'compiled code', x: cx, y: cy };
        })());
      }
      return { rel, ...(await cache.get(key)) };
    });
    const differ = results.filter(r => r.state === 'differ');
    const failed = results.filter(r => r.state === 'failed');
    const metaDiff = meta ? diffMetadata(packMetadata(a, metaA), packMetadata(b, metaB)) : [];
    return { programs: progs.length, differ, failed, meta: metaDiff, ok: !differ.length && !failed.length && !metaDiff.length };
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

export function firstDifference(x, y, context = 3) {
  const a = (x ?? '').split('\n'), b = (y ?? '').split('\n');
  let i = 0;
  while (i < a.length && a[i] === b[i]) i++;
  return [...a.slice(i, i + context).map(l => '- ' + l), ...b.slice(i, i + context).map(l => '+ ' + l)];
}

// fast: the defaults and the five presets. full: also every non default value of every option, on its own.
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

function profileSets(props, name) {
  const line = props.replace(/\\\r?\n/g, ' ').split(/\r?\n/).find(l => l.startsWith(`profile.${name} =`) || l.startsWith(`profile.${name}=`));
  const sets = {};
  for (const token of line.slice(line.indexOf('=') + 1).trim().split(/\s+/)) {
    const [key, value] = token.split(/[=:]/);
    if (value !== undefined) sets[key] = value;
  }
  return sets;
}

// Every macro of settings.glsl whose value can depend on the option: the option itself, macros whose value names a derived
// name, and macros defined inside an #if or #elif branch whose condition names a derived name. Repeated until no new name
// appears. The branch rule is conservative: #else counts as the condition of the whole group.
export function derivedNames(settings, option) {
  const names = new Set([option]);
  const mentions = text => [...names].some(n => new RegExp(String.raw`\b${n}\b`).test(text));
  const defines = [];
  const stack = [];
  for (const line of settings.split(/\r?\n/)) {
    const d = line.match(/^\s*#\s*(if|ifdef|ifndef|elif|else|endif|define)\b(.*)$/);
    if (!d) continue;
    if (d[1] === 'if' || d[1] === 'ifdef' || d[1] === 'ifndef') stack.push(d[2]);
    else if (d[1] === 'elif') stack[stack.length - 1] += ' ' + d[2];
    else if (d[1] === 'endif') stack.pop();
    else if (d[1] === 'define') {
      const m = d[2].match(/^\s+(\w+)\s*(.*)$/);
      if (m) defines.push({ name: m[1], value: m[2], conditions: stack.join(' ') });
    }
  }
  for (let grown = true; grown;) {
    grown = false;
    for (const def of defines) {
      if (!names.has(def.name) && (mentions(def.value) || mentions(def.conditions))) { names.add(def.name); grown = true; }
    }
  }
  return names;
}

// Option names of --set that settings.glsl does not define.
export function unknownOptions(root, names) {
  const settings = fs.readFileSync(path.join(root, 'shaders', 'settings.glsl'), 'utf8');
  const known = new Set([...settings.matchAll(/^\s*#\s*define\s+(\w+)/gm)].map(m => m[1]));
  return names.filter(n => !known.has(n));
}

// A single option value can only change programs whose source names the option or a name derived from it.
export function referencing(root, option) {
  const pack = treeOf(root, {});
  const files = new Map([...pack.tree].filter(([rel]) => rel !== 'settings.glsl').map(([rel, full]) => [rel, fs.readFileSync(full, 'utf8')]));
  const derived = [...derivedNames(fs.readFileSync(pack.tree.get('settings.glsl'), 'utf8'), option)];
  const any = new RegExp(String.raw`\b(${derived.join('|')})\b`);
  return rel => {
    try {
      return preprocess(rel, pack.tree).files.some(f => f !== 'settings.glsl' && any.test(files.get(f) ?? ''));
    } catch {
      return true;
    }
  };
}

async function main() {
  const argv = process.argv.slice(2);
  const o = { sets: {}, show: 0, tier: 'fast', meta: true };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--a') o.a = path.resolve(argv[++i]);
    else if (argv[i] === '--b') o.b = path.resolve(argv[++i]);
    else if (argv[i] === '--set') for (const kv of argv[++i].split(',').filter(Boolean)) { const [k, v] = kv.split('='); o.sets[k] = v; }
    else if (argv[i] === '--show') o.show = Number(argv[++i]);
    else if (argv[i] === '--tier') o.tier = argv[++i];
    else if (argv[i] === '--no-meta') o.meta = false;
    else { console.error(`unknown argument: ${argv[i]}`); process.exit(2); }
  }
  if (!o.a || !o.b) { console.error('usage: node tools/compiled_identity.mjs --a DIR --b DIR [--set N=V,..] [--tier fast|full] [--show N] [--no-meta]'); process.exit(2); }
  const unknown = [...unknownOptions(o.a, Object.keys(o.sets)), ...unknownOptions(o.b, Object.keys(o.sets))];
  if (unknown.length) { console.error(`unknown option name in --set: ${[...new Set(unknown)].join(', ')}`); process.exit(2); }
  const bin = findBinary();
  const configs = Object.keys(o.sets).length ? [{ name: 'custom', sets: o.sets }] : configurations(o.b, o.tier);
  const cache = new Map();
  let bad = 0, shown = 0;
  const seenMeta = new Set();
  const seen = new Set();
  const started = Date.now();
  for (const [index, c] of configs.entries()) {
    const only = c.option ? referencing(o.b, c.option) : null;
    const r = await compareTrees({ a: o.a, b: o.b, sets: c.sets, bin, meta: o.meta && !c.option, only, cache });
    for (const m of r.meta) if (!seenMeta.has(m)) { seenMeta.add(m); console.log(`META ${c.name}: ${m}`); }
    for (const d of [...r.failed, ...r.differ]) {
      const key = `${d.state} ${d.rel}: ${d.why}`;
      if (seen.has(key)) continue;
      seen.add(key);
      console.log(`${d.state.toUpperCase()} ${c.name}: ${d.rel} (${d.why})`);
      if (shown < o.show && d.x) { shown++; for (const l of firstDifference(d.x, d.y)) console.log('    ' + l); }
    }
    if (!r.ok) bad++;
    if ((index + 1) % 50 === 0) console.log(`... ${index + 1}/${configs.length} configurations`);
  }
  console.log(`configurations ${configs.length}, differing ${bad}, ${((Date.now() - started) / 1000).toFixed(0)} s`);
  process.exit(bad ? 1 : 0);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();

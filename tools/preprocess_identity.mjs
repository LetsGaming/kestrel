import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { walk, preprocess, findBinary, runGlslang } from './check_glsl.mjs';

// Preprocessor identity check between two pack trees (no GPU). Every deferred program of every dimension is run through
// glslang -E on both trees with the same option overrides, #line and blank lines are dropped, and the texts are compared.
//   node tools/preprocess_identity.mjs --a DIR --b DIR [--set NAME=VALUE,NAME=VALUE] [--show N] [--jobs N]
// DIR is a repo root (it holds shaders/). Without --set both sides use their own defaults. --set rewrites the #define value
// of each named option in settings.glsl of both trees. Exit code 0 when no program differs, 1 otherwise.
const STAGES = { '.vsh': 'vert', '.fsh': 'frag', '.gsh': 'geom', '.csh': 'comp' };
const DIMS = ['world0', 'world-1', 'world1'];

function treeOf(root, sets, tmp, tag) {
  const tree = new Map();
  for (const f of walk(path.join(root, 'shaders'))) tree.set(f.rel, f.full);
  if (Object.keys(sets).length) {
    const real = tree.get('settings.glsl');
    let text = fs.readFileSync(real, 'utf8');
    for (const [name, value] of Object.entries(sets)) {
      const re = new RegExp(String.raw`^(\s*#\s*define\s+${name}\s+)(\S+)`, 'm');
      if (!re.test(text)) throw new Error(`${tag}: option ${name} not found in settings.glsl`);
      text = text.replace(re, `$1${value}`);
    }
    const out = path.join(tmp, tag + '_settings.glsl');
    fs.writeFileSync(out, text);
    tree.set('settings.glsl', out);
  }
  return tree;
}

export const normalise = text => text.split(/\r?\n/).filter(l => l.trim() && !/^\s*#line\b/.test(l)).join('\n');

export function programsOf(tree) {
  return [...tree.keys()].filter(r => DIMS.some(d => r.startsWith(d + '/')) && STAGES[path.extname(r)]).sort();
}

async function pool(items, jobs, fn) {
  const out = new Array(items.length);
  let i = 0;
  await Promise.all(Array.from({ length: jobs }, async () => {
    while (i < items.length) { const k = i++; out[k] = await fn(items[k]); }
  }));
  return out;
}

export async function compare({ a, b, sets = {}, jobs = os.cpus().length, bin = findBinary() }) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'ident-'));
  try {
    const ta = treeOf(a, sets, tmp, 'a'), tb = treeOf(b, sets, tmp, 'b');
    const progs = [...new Set([...programsOf(ta), ...programsOf(tb)])].sort();
    const run = async (tree, rel, tag) => {
      if (!tree.has(rel)) return null;
      const { source } = preprocess(rel, tree);
      const file = path.join(tmp, `${tag}_${rel.replace(/[\/]/g, '_')}`);
      fs.writeFileSync(file, source);
      const r = await new Promise(resolve => {
        import('node:child_process').then(({ spawn }) => {
          const p = spawn(bin, ['-E', '-S', STAGES[path.extname(rel)], file], { windowsHide: true });
          let buf = '';
          p.stdout.on('data', d => (buf += d)); p.stderr.on('data', d => (buf += d));
          p.on('close', () => resolve(buf));
        });
      });
      return normalise(r);
    };
    const results = await pool(progs, jobs, async rel => {
      const [x, y] = await Promise.all([run(ta, rel, 'a'), run(tb, rel, 'b')]);
      return { rel, same: x === y, onlyA: x !== null && y === null, onlyB: x === null && y !== null, x, y };
    });
    return { programs: progs.length, differ: results.filter(r => !r.same), results };
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

export function lineDiff(x, y, max = 6) {
  const la = (x ?? '').split('\n'), lb = (y ?? '').split('\n');
  const sb = new Set(lb), sa = new Set(la);
  return [...la.filter(l => !sb.has(l)).slice(0, max).map(l => '- ' + l), ...lb.filter(l => !sa.has(l)).slice(0, max).map(l => '+ ' + l)];
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const argv = process.argv.slice(2);
  const o = { sets: {}, show: 0 };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--a') o.a = path.resolve(argv[++i]);
    else if (argv[i] === '--b') o.b = path.resolve(argv[++i]);
    else if (argv[i] === '--set') for (const kv of argv[++i].split(',').filter(Boolean)) { const [k, v] = kv.split('='); o.sets[k] = v; }
    else if (argv[i] === '--show') o.show = Number(argv[++i]);
    else if (argv[i] === '--jobs') o.jobs = Number(argv[++i]);
  }
  if (!o.a || !o.b) { console.error('usage: node tools/preprocess_identity.mjs --a DIR --b DIR [--set NAME=VALUE,...] [--show N] [--jobs N]'); process.exit(2); }
  const r = await compare(o);
  console.log(`programs ${r.programs}, differing ${r.differ.length}`);
  for (const d of r.differ.slice(0, o.show || 0)) { console.log('== ' + d.rel); for (const l of lineDiff(d.x, d.y)) console.log('  ' + l); }
  if (r.differ.length && !o.show) for (const d of r.differ.slice(0, 10)) console.log('  ' + d.rel);
  process.exit(r.differ.length ? 1 : 0);
}

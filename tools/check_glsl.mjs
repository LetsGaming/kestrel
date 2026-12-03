import { spawn, spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { applySets, configurationsFor } from './lib/option_sets.mjs';

// Offline GLSL compile check, no GPU. Needs the glslang binary (PATH, GLSLANG, or ~/tools/glslang/bin).
//   node tools/check_glsl.mjs [--variant deferred|forward] [--dim world0|world-1|world1] [--file SUBSTR]
//                             [--configs defaults|presets|sweep] [--root DIR]
//                             [--jobs N] [--show-ignored] [--keep-tmp] [--verbose]
// --configs presets (the default) compiles every program with the defaults and with each preset. sweep adds every other
// value of every option on its own (about 270 configurations, several minutes).
// Exit code: 0 clean, 1 real errors, 2 setup problem or nothing to compile.
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
// The forward variant exists only when a shaders_forward overlay folder is present.
export const VARIANTS = fs.existsSync(path.join(ROOT, 'shaders_forward')) ? ['deferred', 'forward'] : ['deferred'];
const DIMS = ['world0', 'world-1', 'world1'];
const STAGES = { '.vsh': 'vert', '.fsh': 'frag', '.gsh': 'geom', '.csh': 'comp' };
const IGNORE_FILE = path.join(ROOT, 'tools', 'check_glsl_ignore.txt');
const LOCAL_DEFAULT = path.join(os.homedir(), 'tools', 'glslang', 'bin', 'glslang.exe');

// Iris injects these macros into every program. The pack only needs the ones listed here.
const PRELUDE = [
  '#define IS_IRIS 1',
  '#define MC_VERSION 12100',
  '#define MC_GL_VERSION 460',
  '#define MC_GLSL_VERSION 330',
  '#define MC_RENDER_STAGE_HAND_SOLID 1',
  '#define MC_RENDER_STAGE_HAND_TRANSLUCENT 2',
  '#define MC_RENDER_STAGE_ENTITIES 3',
  '#define MC_RENDER_STAGE_NONE 4',
  '#define MC_RENDER_STAGE_BLOCK_ENTITIES 5',
  '#define MC_RENDER_STAGE_OUTLINE 6',
  '#define MC_RENDER_STAGE_DEBUG 7',
].join('\n');

export function findBinary() {
  const tried = [];
  const test = cmd => {
    tried.push(cmd);
    const r = spawnSync(cmd, ['--version'], { encoding: 'utf8' });
    return !r.error && r.status === 0;
  };
  if (process.env.GLSLANG) {
    if (test(process.env.GLSLANG)) return process.env.GLSLANG;
    throw new Error(`GLSLANG=${process.env.GLSLANG} does not run`);
  }
  for (const name of ['glslangValidator', 'glslang']) if (test(name)) return name;
  if (fs.existsSync(LOCAL_DEFAULT) && test(LOCAL_DEFAULT)) return LOCAL_DEFAULT;
  throw new Error(`glslang not found. Tried: ${tried.join(', ')}. Set GLSLANG to the binary path.`);
}

export function walk(dir, base = dir, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, e.name);
    if (e.isDirectory()) walk(full, base, out);
    else out.push({ full, rel: path.relative(base, full).split(path.sep).join('/') });
  }
  return out;
}

// Virtual pack tree: rel path (posix) to real file. The forward overlay replaces or adds files. With sets, settings.glsl is
// a copy in tmp with those option values.
export function packTree(variant, { root = ROOT, sets = {}, tmp = os.tmpdir() } = {}) {
  const tree = new Map();
  for (const f of walk(path.join(root, 'shaders'))) tree.set(f.rel, f.full);
  if (variant === 'forward') for (const f of walk(path.join(root, 'shaders_forward'))) tree.set(f.rel, f.full);
  if (Object.keys(sets).length && tree.has('settings.glsl')) {
    const text = applySets(fs.readFileSync(tree.get('settings.glsl'), 'utf8'), sets);
    const file = path.join(tmp, `settings_${crypto.createHash('sha1').update(text).digest('hex')}.glsl`);
    if (!fs.existsSync(file)) fs.writeFileSync(file, text);
    tree.set('settings.glsl', file);
  }
  return tree;
}

// Iris include rules: a leading slash is relative to the pack root, otherwise relative to the including file.
export function preprocess(entryRel, tree) {
  const files = [];
  const ids = new Map();
  const idOf = rel => {
    if (!ids.has(rel)) { ids.set(rel, files.length); files.push(rel); }
    return ids.get(rel);
  };
  const out = [];
  let version = '#version 330 core';
  const expand = (rel, stack) => {
    if (stack.includes(rel)) throw new Error(`include cycle: ${[...stack, rel].join(' -> ')}`);
    const real = tree.get(rel);
    if (!real) throw new Error(`missing include: ${rel} (from ${stack[stack.length - 1] ?? 'entry'})`);
    const id = idOf(rel);
    const lines = fs.readFileSync(real, 'utf8').split(/\r?\n/);
    out.push(`#line 1 ${id}`);
    lines.forEach((line, i) => {
      const inc = /^\s*#include\s+"([^"]+)"/.exec(line);
      const ver = /^\s*#version\b/.exec(line);
      if (inc) {
        const target = inc[1].startsWith('/')
          ? inc[1].slice(1)
          : path.posix.normalize(path.posix.join(path.posix.dirname(rel), inc[1]));
        try {
          expand(target, [...stack, rel]);
        } catch (e) {
          e.at = e.at ?? `${rel}:${i + 1}`;
          throw e;
        }
        out.push(`#line ${i + 2} ${id}`);
      } else if (ver && stack.length === 0) {
        version = line.trim();
        out.push('');
      } else {
        out.push(line);
      }
    });
  };
  expand(entryRel, []);
  return { source: [version, PRELUDE, ...out].join('\n') + '\n', files };
}

function loadIgnores() {
  if (!fs.existsSync(IGNORE_FILE)) return [];
  return fs.readFileSync(IGNORE_FILE, 'utf8').split(/\r?\n/)
    .map(l => l.trim()).filter(l => l && !l.startsWith('#'))
    .map(l => {
      const [fileGlob, msg, ...note] = l.split('|').map(s => s.trim());
      const re = new RegExp('^' + fileGlob.split('*').map(s => s.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('.*') + '$');
      return { fileRe: re, msg, note: note.join(' | '), hits: 0 };
    });
}

export function parseErrors(output, files, entryRel) {
  const errs = [];
  for (const line of output.split(/\r?\n/)) {
    const m = /^(ERROR|WARNING): (\d+):(\d+): (.*)$/.exec(line);
    if (m) {
      if (m[1] === 'WARNING' || /^'' : compilation terminated/.test(m[4])) continue;
      errs.push({ file: files[Number(m[2])] ?? entryRel, line: Number(m[3]), msg: m[4] });
      continue;
    }
    const g = /^ERROR: (.*)$/.exec(line);
    if (g && !/compilation errors|No code generated|Linking/.test(g[1])) errs.push({ file: entryRel, line: 0, msg: g[1] });
  }
  return errs;
}

export function runGlslang(bin, srcPath, stage) {
  return new Promise(resolve => {
    const p = spawn(bin, ['-S', stage, srcPath], { windowsHide: true });
    let buf = '';
    p.stdout.on('data', d => (buf += d));
    p.stderr.on('data', d => (buf += d));
    p.on('error', e => resolve({ code: -1, output: String(e) }));
    p.on('close', code => resolve({ code, output: buf }));
  });
}

function parseArgs(argv) {
  const o = { variants: VARIANTS, dims: DIMS, file: null, root: ROOT, configs: 'presets', jobs: Math.max(2, os.cpus().length - 1), showIgnored: false, keepTmp: false, verbose: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    const val = () => argv[++i];
    if (a === '--variant') { o.variants = [val()]; if (!VARIANTS.includes(o.variants[0])) throw new Error(`--variant needs ${VARIANTS.join('|')}`); }
    else if (a === '--dim') { o.dims = [val()]; if (!DIMS.includes(o.dims[0])) throw new Error('--dim needs world0|world-1|world1'); }
    else if (a === '--file') o.file = val();
    else if (a === '--root') o.root = path.resolve(val());
    else if (a === '--configs') { o.configs = val(); configurationsFor(o.configs, ROOT); }
    else if (a === '--jobs') o.jobs = Math.max(1, Number(val()) || 1);
    else if (a === '--show-ignored') o.showIgnored = true;
    else if (a === '--keep-tmp') o.keepTmp = true;
    else if (a === '--verbose') o.verbose = true;
    else throw new Error(`unknown argument: ${a}`);
  }
  return o;
}

async function main() {
  const o = parseArgs(process.argv.slice(2));
  let bin;
  try { bin = findBinary(); } catch (e) { console.error(e.message); process.exit(2); }
  const ver = spawnSync(bin, ['--version'], { encoding: 'utf8' }).stdout.split(/\r?\n/)[0];
  console.log(`glslang: ${bin} (${ver})`);
  const ignores = loadIgnores();
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'solane_glsl_'));
  const jobs = [];
  const setupErrors = [];
  const configs = configurationsFor(o.configs, o.root);
  for (const config of configs) {
    for (const variant of o.variants) {
      const tree = packTree(variant, { root: o.root, sets: config.sets, tmp });
      for (const rel of [...tree.keys()].sort()) {
        const ext = path.posix.extname(rel);
        const [dim, ...rest] = rel.split('/');
        if (!STAGES[ext] || rest.length !== 1 || !o.dims.includes(dim)) continue;
        if (o.file && !rel.includes(o.file)) continue;
        jobs.push({ variant, rel, stage: STAGES[ext], tree, config: config.name });
      }
    }
  }
  if (!jobs.length) {
    console.error(`no programs to compile (variants ${o.variants.join(', ')}; dims ${o.dims.join(', ')}${o.file ? `; file ${o.file}` : ''}; root ${o.root})`);
    fs.rmSync(tmp, { recursive: true, force: true });
    process.exit(2);
  }
  console.log(`compiling ${jobs.length} programs (${o.variants.join(', ')}; ${o.dims.join(', ')}; ${configs.length} configuration${configs.length === 1 ? '' : 's'}: ${o.configs})`);

  const real = [];
  const ignored = [];
  let done = 0;
  let idx = 0;
  const worker = async () => {
    while (idx < jobs.length) {
      const job = jobs[idx++];
      const label = `${job.variant}:${job.rel}${job.config === 'defaults' ? '' : ` [${job.config}]`}`;
      let pre;
      try {
        pre = preprocess(job.rel, job.tree);
      } catch (e) {
        setupErrors.push({ label, msg: e.message, at: e.at });
        done++;
        continue;
      }
      const src = path.join(tmp, `${job.config.replace(/\W/g, '_')}_${job.variant}_${job.rel.replace(/[\\/]/g, '_')}`);
      fs.writeFileSync(src, pre.source);
      const r = await runGlslang(bin, src, job.stage);
      done++;
      if (o.verbose) console.log(`  ${r.code === 0 ? 'ok  ' : 'FAIL'} ${label}`);
      if (r.code === 0) continue;
      let errs = parseErrors(r.output, pre.files, job.rel);
      if (!errs.length) errs = [{ file: job.rel, line: 0, msg: r.output.trim().split(/\r?\n/).slice(0, 3).join(' / ') }];
      for (const e of errs) {
        const hit = ignores.find(ig => ig.fileRe.test(e.file) && e.msg.includes(ig.msg));
        const rec = { label, ...e };
        if (hit) { hit.hits++; ignored.push({ ...rec, note: hit.note }); } else real.push(rec);
      }
    }
  };
  await Promise.all(Array.from({ length: Math.min(o.jobs, jobs.length || 1) }, worker));
  if (!o.keepTmp) fs.rmSync(tmp, { recursive: true, force: true });
  else console.log(`kept ${tmp}`);

  // One error in a shared include shows up in many programs. Group by file, line and message.
  const groups = new Map();
  for (const e of real) {
    const k = `${e.file}:${e.line}: ${e.msg}`;
    if (!groups.has(k)) groups.set(k, []);
    groups.get(k).push(e.label);
  }
  for (const s of setupErrors) console.log(`SETUP ${s.label}: ${s.msg}${s.at ? ` (at ${s.at})` : ''}`);
  for (const [k, labels] of [...groups].sort()) {
    console.log(`ERROR shaders/${k}\n      in ${labels.length} program(s): ${labels.slice(0, 3).join(', ')}${labels.length > 3 ? ', ...' : ''}`);
  }
  if (o.showIgnored) for (const e of ignored) console.log(`ignored shaders/${e.file}:${e.line}: ${e.msg} [${e.note}]`);
  const unused = ignores.filter(i => i.hits === 0);
  for (const i of unused) console.log(`note: ignore entry never matched: ${i.fileRe.source} | ${i.msg}`);
  console.log(`done: ${jobs.length} programs, ${groups.size} distinct errors, ${setupErrors.length} setup errors, ${ignored.length} ignored`);
  process.exit(groups.size || setupErrors.length ? 1 : 0);
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) main();

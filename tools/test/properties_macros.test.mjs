import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { analyze, parseSettings } from '../check_options.mjs';

// Pair test. shaders.properties switches programs and sizes buffers with its own `#if` lines. The include
// files decide the same things with macros (CLOUD_BUFFERED, SKYMAP_ACTIVE, VL_DIV, ...). Nothing links the two, so a
// change on one side alone fails silently. Six failure modes this test guards:
//   1. a program is disabled while its consumer macro is on (the consumer reads a buffer nobody writes);
//   2. a program is enabled while its consumer macro is off (a wasted pass);
//   3. a buffer size differs from the divisor the consumer assumes;
//   4. a buffer keeps a size although the pass is off, or has no size although the pass is on;
//   5. the per dimension deferred3 switch and the shared colortex10 size disagree with the Overworld, Nether or End macro;
//   6. an option value used on one side only (an identifier the evaluator does not know) or syntax the evaluator
//      does not support: both fail loudly instead of reading as 0.
// The evaluator handles only what these files use: #if #ifdef #ifndef #elif #else #endif #define #undef #include,
// defined(X), ! && || == != < <= > >=, parentheses, integer and float literals, object like macros.

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const SHADERS = path.join(REPO, 'shaders');
const read = rel => fs.readFileSync(path.join(SHADERS, rel), 'utf8');

function tokenize(expr) {
  const toks = [];
  const re = /\s*(?:(\d+\.?\d*(?:[eE][+-]?\d+)?[uUfF]?)|([A-Za-z_]\w*)|(&&|\|\||==|!=|<=|>=|[()!<>-]))/y;
  let i = 0;
  expr = expr.trim();
  while (i < expr.length) {
    re.lastIndex = i;
    const m = re.exec(expr);
    if (!m) throw new Error(`unsupported syntax in #if expression "${expr}" at "${expr.slice(i)}"`);
    toks.push(m[1] !== undefined ? { n: parseFloat(m[1]) } : m[2] !== undefined ? { id: m[2] } : { op: m[3] });
    i = re.lastIndex;
  }
  return toks;
}

function evalExpr(expr, ctx, depth = 0) {
  if (depth > 16) throw new Error(`macro recursion too deep in "${expr}"`);
  const t = tokenize(expr);
  let p = 0;
  const peek = () => t[p];
  const eat = op => { if (t[p]?.op === op) { p++; return true; } return false; };
  const ident = name => {
    if (ctx.macros.has(name)) {
      const m = ctx.macros.get(name);
      if (m.fn) throw new Error(`function like macro ${name} used in #if "${expr}"`);
      if (m.value.trim() === '') throw new Error(`empty macro ${name} used in #if "${expr}"`);
      return evalExpr(m.value, ctx, depth + 1);
    }
    if (ctx.strict) throw new Error(`unknown identifier ${name} in #if "${expr}"`);
    return 0;
  };
  const primary = () => {
    const x = t[p++];
    if (!x) throw new Error(`unexpected end of #if expression "${expr}"`);
    if (x.n !== undefined) return x.n;
    if (x.op === '(') { const v = or(); if (!eat(')')) throw new Error(`missing ) in "${expr}"`); return v; }
    if (x.op === '!') return primary() ? 0 : 1;
    if (x.op === '-') return -primary();
    if (x.id === 'defined') {
      const paren = eat('(');
      const n = t[p++]?.id;
      if (!n) throw new Error(`bad defined() in "${expr}"`);
      if (paren && !eat(')')) throw new Error(`missing ) after defined in "${expr}"`);
      return ctx.macros.has(n) ? 1 : 0;
    }
    if (x.id) {
      if (t[p]?.op === '(') throw new Error(`function call syntax ${x.id}(...) in #if "${expr}"`);
      return ident(x.id);
    }
    throw new Error(`unexpected "${x.op}" in "${expr}"`);
  };
  const rel = () => {
    let a = primary();
    for (;;) {
      const o = peek()?.op;
      if (o === '<' || o === '<=' || o === '>' || o === '>=') { p++; const b = primary(); a = o === '<' ? +(a < b) : o === '<=' ? +(a <= b) : o === '>' ? +(a > b) : +(a >= b); } else return a;
    }
  };
  const eq = () => {
    let a = rel();
    for (;;) {
      const o = peek()?.op;
      if (o === '==' || o === '!=') { p++; const b = rel(); a = o === '==' ? +(a === b) : +(a !== b); } else return a;
    }
  };
  const and = () => { let a = eq(); while (eat('&&')) { const b = eq(); a = a && b ? 1 : 0; } return a; };
  const or = () => { let a = and(); while (eat('||')) { const b = and(); a = a || b ? 1 : 0; } return a; };
  const v = or();
  if (p !== t.length) throw new Error(`trailing tokens in #if expression "${expr}"`);
  return v;
}

const LINE_CACHE = new Map();
function logicalLines(text) {
  if (LINE_CACHE.has(text)) return LINE_CACHE.get(text);
  const out = logicalLinesRaw(text);
  LINE_CACHE.set(text, out);
  return out;
}
function logicalLinesRaw(text) {
  const noBlock = text.replace(/\/\*[\s\S]*?\*\//g, m => m.replace(/[^\n]/g, ' '));
  const out = [];
  let acc = '';
  for (const raw of noBlock.split(/\r?\n/)) {
    const line = raw.replace(/\/\/.*$/, '');
    if (/\\\s*$/.test(line)) { acc += line.replace(/\\\s*$/, ' '); continue; }
    out.push(acc + line);
    acc = '';
  }
  return out;
}

// Walks a text with conditional directives. onLine(line) gets every active non directive line.
function walk(text, ctx, onLine, onInclude) {
  const stack = [];
  const active = () => stack.every(s => s.on);
  for (const line of logicalLines(text)) {
    const m = line.match(/^\s*#\s*(\w+)\s*(.*)$/);
    if (!m) { if (active()) onLine?.(line); continue; }
    const [, d, rest] = m;
    if (d === 'if' || d === 'ifdef' || d === 'ifndef') {
      let v = false;
      if (active()) v = d === 'if' ? !!evalExpr(rest, ctx) : (ctx.macros.has(rest.trim()) === (d === 'ifdef'));
      stack.push({ on: v, taken: v, outer: active() });
    } else if (d === 'elif') {
      const s = stack[stack.length - 1];
      if (!s) throw new Error('#elif without #if');
      if (s.taken || !s.outer) s.on = false;
      else { s.on = !!evalExpr(rest, ctx); s.taken = s.on; }
    } else if (d === 'else') {
      const s = stack[stack.length - 1];
      if (!s) throw new Error('#else without #if');
      s.on = !s.taken && s.outer;
      s.taken = true;
    } else if (d === 'endif') {
      if (!stack.pop()) throw new Error('#endif without #if');
    } else if (!active()) {
      continue;
    } else if (d === 'define') {
      const dm = rest.match(/^(\w+)(\()?\s*(.*)$/);
      if (!dm) throw new Error(`bad #define "${rest}"`);
      const [, name, paren, tail] = dm;
      if (paren) ctx.macros.set(name, { fn: true, value: '' });
      else if (!ctx.fixed.has(name)) ctx.macros.set(name, { value: tail });
    } else if (d === 'undef') {
      if (!ctx.fixed.has(rest.trim())) ctx.macros.delete(rest.trim());
    } else if (d === 'include') {
      const im = rest.match(/^"([^"]+)"/);
      if (im) onInclude(im[1]);
    } else if (!ctx.props && !['version', 'extension', 'pragma', 'line', 'error'].includes(d)) {
      throw new Error(`unsupported directive #${d}`);
    }
  }
  if (stack.length) throw new Error('unterminated #if');
}

// settings.glsl option defines are replaced by the given values; everything else in it (derived macros) is kept.
function makeCtx(values, dim) {
  const macros = new Map();
  const fixed = new Set();
  for (const [k, v] of Object.entries(values)) { macros.set(k, { value: String(v) }); fixed.add(k); }
  for (const [k, v] of Object.entries({ DIMENSION: dim, STAGE_FRAGMENT: 1, PASS_SCREEN: 1 })) { macros.set(k, { value: String(v) }); fixed.add(k); }
  return { macros, fixed, strict: false };
}

// Macros after processing the listed files in order, like one compile unit.
function unitMacros(files, values, dim) {
  const ctx = makeCtx(values, dim);
  const seen = new Set();
  const run = rel => {
    const key = rel.replace(/^\//, '');
    walk(read(key), ctx, null, inc => { if (!seen.has(inc)) { seen.add(inc); run(inc); } });
  };
  for (const f of files) { seen.add(f); run(f); }
  return ctx.macros;
}

function parseLines(propsText, values, dim) {
  const ctx = makeCtx(values, dim);
  ctx.strict = true;
  ctx.props = true;
  const disabled = new Set();
  const sizes = new Map();
  walk(propsText, ctx, line => {
    let m = line.match(/^\s*program\.([\w-]+\/\w+)\.enabled\s*=\s*(\w+)\s*$/);
    if (m) { if (m[2] === 'false') disabled.add(m[1]); else if (m[2] !== 'true') throw new Error(`unsupported program enable value ${m[2]}`); return; }
    m = line.match(/^\s*size\.buffer\.(\w+)\s*=\s*([\d.]+)\s+([\d.]+)\s*$/);
    if (m) sizes.set(m[1], [Number(m[2]), Number(m[3])]);
    else if (/^\s*(program\.|size\.|scale\.)/.test(line) && !/^\s*program\.[\w-]+\/\w+\.(enabled|depth)/.test(line)) throw new Error(`unsupported gating line "${line.trim()}"`);
  }, () => { throw new Error('#include in shaders.properties'); });
  return { disabled, sizes };
}

const DIMS = [-1, 0, 1];
const prog = (dim, name) => `world${dim}/${name}`;
const num = (macros, name) => {
  assert.ok(macros.has(name), `${name} is not defined`);
  return evalExpr(macros.get(name).value, { macros, fixed: new Set(), strict: false });
};
const isOn = (macros, name) => macros.has(name);
const en = (p, d, name) => !p.disabled.has(prog(d, name));

// Each pair: a title, the dimensions it applies to, the compile unit that defines the macros, and a check(props, macros, dim).
const WATER = ['/settings.glsl', '/include/water_view.glsl'];
const LIGHTSHADOW = ['/settings.glsl', '/include/lighting/lightshadow.glsl'];
const CLOUDS = ['/settings.glsl', '/include/sky/clouds.glsl'];
// sizeIs: the buffer is 1 / divisor of the screen on both sides.
const sizeIs = (p, buf, div) => { const s = p.sizes.get(buf); return !!s && Math.abs(s[0] * div - 1) < 1e-3 && Math.abs(s[1] * div - 1) < 1e-3; };
// gate: the program is enabled exactly when the macro is on, and each listed buffer has a size exactly then.
const gate = (p, m, d, program, macroOn, buffers = []) => [
  `${program} enabled ${en(p, d, program)}, macro ${macroOn}, sized ${buffers.map(b => `${b} ${p.sizes.has(b)}`).join(' ')}`,
  en(p, d, program) === macroOn && buffers.every(b => p.sizes.has(b) === macroOn)];
const PAIRS = [
  { title: 'deferred1 (clouds) <-> CLOUDS_ACTIVE and CLOUD_BUFFERED, colortex9 sized', dims: [0], files: CLOUDS,
    check: (p, m, d) => gate(p, m, d, 'deferred1', isOn(m, 'CLOUDS_ACTIVE') && isOn(m, 'CLOUD_BUFFERED'), ['colortex9']) },
  { title: 'colortex9 size <-> CLOUD_BUF_DIV', dims: [0], files: CLOUDS, when: (p, m, d) => en(p, d, 'deferred1'),
    check: (p, m) => [`colortex9 ${p.sizes.get('colortex9')}, divisor ${num(m, 'CLOUD_BUF_DIV')}`, sizeIs(p, 'colortex9', num(m, 'CLOUD_BUF_DIV'))] },
  { title: 'prepare (cloud shadow map) <-> CS_MAP_ON, colortex13 sized', dims: [0], files: CLOUDS,
    check: (p, m, d) => gate(p, m, d, 'prepare', isOn(m, 'CLOUDS_ACTIVE') && isOn(m, 'CS_MAP_ON'), ['colortex13']) },
  { title: 'begin (cloud weather bake) <-> CLOUD_BAKE_READ', dims: [0], files: CLOUDS,
    check: (p, m, d) => gate(p, m, d, 'begin', isOn(m, 'CLOUD_BAKE_READ')) },
  { title: 'deferred4 (sky map) <-> SKYMAP_ACTIVE, colortex12 sized', dims: [0], files: ['/settings.glsl', '/include/sky/skymap.glsl'],
    check: (p, m, d) => gate(p, m, d, 'deferred4', isOn(m, 'SKYMAP_ACTIVE'), ['colortex12']) },
  { title: 'deferred4 <-> SSR_ACTIVE (same gate as the sky map)', dims: [0], files: [...WATER, '/include/ssr.glsl'],
    check: (p, m, d) => gate(p, m, d, 'deferred4', isOn(m, 'SSR_ACTIVE')) },
  { title: 'deferred (AO) <-> AO_TAPS_PER_SIDE, colortex4 sized (Overworld only)', dims: [-1, 0, 1], files: ['/settings.glsl', '/program/deferred_ao.glsl'],
    // Buffer sizes are global, so colortex4 stays sized in the Nether and the End, where the pass is off (nothing writes or reads it there).
    check: (p, m, d) => gate(p, m, d, 'deferred', isOn(m, 'AO_TAPS_PER_SIDE'), d === 0 ? ['colortex4'] : []) },
  { title: 'deferred3 (Overworld volumetric light) <-> VL_ACTIVE', dims: [0], files: ['/settings.glsl', '/include/post/vl.glsl'],
    check: (p, m, d) => gate(p, m, d, 'deferred3', isOn(m, 'VL_ACTIVE')) },
  { title: 'deferred3 (Nether) <-> NETHERVOL_ACTIVE', dims: [-1], files: ['/settings.glsl', '/include/post/nether.glsl'],
    check: (p, m, d) => gate(p, m, d, 'deferred3', isOn(m, 'NETHERVOL_ACTIVE')) },
  { title: 'deferred3 (End) <-> DIMVOL_ACTIVE', dims: [1], files: ['/settings.glsl', '/include/post/dimvol.glsl'],
    check: (p, m, d) => gate(p, m, d, 'deferred3', isOn(m, 'DIMVOL_ACTIVE')) },
  { title: 'colortex10 size <-> VL_DIV', dims: [0], files: ['/settings.glsl', '/include/post/vl.glsl'], when: (p, m) => isOn(m, 'VL_ACTIVE'),
    check: (p, m) => [`colortex10 ${p.sizes.get('colortex10')}, divisor ${num(m, 'VL_DIV')}`, sizeIs(p, 'colortex10', num(m, 'VL_DIV'))] },
  { title: 'colortex10 size <-> NETHERVOL_DIV', dims: [-1], files: ['/settings.glsl', '/include/post/nether.glsl'], when: (p, m) => isOn(m, 'NETHERVOL_ACTIVE'),
    check: (p, m) => [`colortex10 ${p.sizes.get('colortex10')}, divisor ${num(m, 'NETHERVOL_DIV')}`, sizeIs(p, 'colortex10', num(m, 'NETHERVOL_DIV'))] },
  { title: 'colortex10 size <-> DIMVOL_DIV', dims: [1], files: ['/settings.glsl', '/include/post/dimvol.glsl'], when: (p, m) => isOn(m, 'DIMVOL_ACTIVE'),
    check: (p, m) => [`colortex10 ${p.sizes.get('colortex10')}, divisor ${num(m, 'DIMVOL_DIV')}`, sizeIs(p, 'colortex10', num(m, 'DIMVOL_DIV'))] },
  { title: 'composite5 (anti aliasing and exposure state) <-> TAA_ENABLED, AA_FXAA, EXPOSURE_MODE', dims: [-1, 0, 1], files: ['/settings.glsl'],
    check: (p, m, d) => gate(p, m, d, 'composite5', ['TAA_ENABLED', 'AA_FXAA', 'EXPOSURE_MODE'].some(n => num(m, n) !== 0)) },
  { title: 'shadowcomp (colored light field) <-> LF_ACTIVE', dims: [0], files: LIGHTSHADOW,
    check: (p, m, d) => gate(p, m, d, 'shadowcomp', isOn(m, 'LF_ACTIVE')) },
  { title: 'shadowcomp1 (second field phase) <-> LF_PHASE1_ACTIVE', dims: [0], files: LIGHTSHADOW,
    check: (p, m, d) => gate(p, m, d, 'shadowcomp1', isOn(m, 'LF_PHASE1_ACTIVE')) },
  { title: 'shadowcomp2 (light shadow volume) <-> LS_ACTIVE', dims: [0], files: LIGHTSHADOW,
    check: (p, m, d) => gate(p, m, d, 'shadowcomp2', isOn(m, 'LS_ACTIVE')) },
  { title: 'colortex6 size <-> BLOOM_RATIO_1', dims: [-1, 0, 1], files: ['/settings.glsl', '/include/post/bloom.glsl'],
    check: (p, m) => [`colortex6 ${p.sizes.get('colortex6')}, ratio ${num(m, 'BLOOM_RATIO_1')}`, sizeIs(p, 'colortex6', num(m, 'BLOOM_RATIO_1'))] },
];

// The cloud dev switches. They are no options, so the last test sets them.
const buffered = m => isOn(m, 'CLOUD_BUFFERED');
const temporal = m => buffered(m) && (num(m, 'CLOUD_DEV_REPROJECT') === 1 || num(m, 'CLOUD_DEV_AMORTIZE') === 1);
const amortized = m => buffered(m) && num(m, 'CLOUD_DEV_AMORTIZE') === 1;
const CLOUD_DEV_PAIRS = [
  { title: 'colortex14 sized <-> temporal cloud path, same size as colortex9', dims: [0], files: CLOUDS,
    check: (p, m) => [`colortex14 ${p.sizes.get('colortex14')}, colortex9 ${p.sizes.get('colortex9')}, temporal ${temporal(m)}`,
      p.sizes.has('colortex14') === temporal(m) && (!temporal(m) || String(p.sizes.get('colortex14')) === String(p.sizes.get('colortex9')))] },
  { title: 'deferred1_a (cloud march) <-> CLOUD_DEV_AMORTIZE, colortex15 sized', dims: [0], files: CLOUDS,
    check: (p, m, d) => gate(p, m, d, 'deferred1_a', amortized(m), ['colortex15']) },
];
PAIRS.push(...CLOUD_DEV_PAIRS);

// The deferred3 pairs for the dimension that does not match (for example the Nether macro in the Overworld) are skipped.
// Option sets: the five profiles, then every option that the properties conditions name, swept alone and in pairs.
function baseValues() {
  const { options } = parseSettings(read('settings.glsl'));
  return Object.fromEntries([...options.values()].map(o => [o.name, o.default]));
}

function optionSets() {
  const settingsText = read('settings.glsl');
  const propsText = read('shaders.properties');
  const r = analyze({ settingsText, propsText, langText: '', ledgerText: null, hidden: [] });
  const { options } = parseSettings(settingsText);
  const base = { ...Object.fromEntries([...options.values()].map(o => [o.name, o.default])) };
  const sets = Object.entries(r.resolved).map(([n, v]) => ({ label: `profile ${n}`, values: { ...base, ...v } }));
  const named = new Set();
  const fromProps = new Set();
  for (const line of propsText.split(/\r?\n/)) {
    const m = line.match(/^\s*#\s*(?:el)?if\s+(.*)$/);
    if (m) for (const id of m[1].match(/[A-Za-z_]\w*/g)) if (options.has(id)) named.add(id);
  }
  const split = [
    ...['config', 'weather', 'density', 'shadow', 'light', 'march', 'thin'].map(n => `include/sky/clouds/${n}.glsl`),
    ...['uw_optics', 'uw_surface', 'uw_clear', 'uw_combined', 'refract'].map(n => `include/water/${n}.glsl`),
  ];
  for (const incl of ['include/sky/clouds.glsl', 'include/sky/skymap.glsl', 'include/ssr.glsl', 'include/post/vl.glsl', 'include/post/nether.glsl', 'include/post/dimvol.glsl', 'include/post/bloom.glsl', 'include/water_view.glsl', ...split]) {
    for (const line of logicalLines(read(incl))) {
      const m = line.match(/^\s*#\s*(?:el)?if\s+(.*)$/);
      if (m) for (const id of m[1].match(/[A-Za-z_]\w*/g)) if (options.has(id)) named.add(id);
    }
  }
  const list = [...named].sort();
  const plist = [...fromProps].sort();
  const allowed = n => options.get(n).allowed;
  for (const prof of ['balanced', 'low', 'ultra']) {
    const b = { ...base, ...r.resolved[prof] };
    for (const a of list) for (const va of allowed(a)) sets.push({ label: `${prof} ${a}=${va}`, values: { ...b, [a]: va } });
  }
  const b = { ...base, ...r.resolved.balanced };
  for (let i = 0; i < plist.length; i++) for (let j = i + 1; j < plist.length; j++) {
    for (const va of allowed(plist[i])) for (const vb of allowed(plist[j])) sets.push({ label: `balanced ${plist[i]}=${va} ${plist[j]}=${vb}`, values: { ...b, [plist[i]]: va, [plist[j]]: vb } });
  }
  return { sets, propsText, named: list, keyOptions: list };
}

test('the evaluator handles the syntax the files use and fails loudly on the rest', () => {
  const ctx = { macros: new Map([['A', { value: '2' }], ['B', { value: '(A >= 2)' }], ['F', { value: '2.0' }], ['FN', { fn: true, value: '' }]]), fixed: new Set(), strict: true };
  assert.equal(evalExpr('A == 2 && B', ctx), 1);
  assert.equal(evalExpr('!defined(C) || A < 1', ctx), 1);
  assert.equal(evalExpr('defined A && F == 2', ctx), 1);
  assert.equal(evalExpr('(A > 1 || C2 == 0) && A != 3', { ...ctx, strict: false }), 1);
  assert.throws(() => evalExpr('NOPE > 0', ctx), /unknown identifier NOPE/);
  assert.throws(() => evalExpr('A + 1', ctx), /unsupported syntax/);
  assert.throws(() => evalExpr('FN(1)', ctx), /function call syntax/);
  assert.throws(() => evalExpr('A B', ctx), /trailing tokens/);
});

test('a pair that diverges is detected', () => {
  const values = { CLOUDS_AMOUNT: 2, CLOUD_QUALITY: 1 };
  const props = parseLines('#if CLOUDS_AMOUNT > 0 && CLOUD_QUALITY > 1\n#else\nprogram.world0/deferred1.enabled = false\n#endif', values, 0);
  assert.ok(props.disabled.has('world0/deferred1'));
  const macros = new Map([['CLOUDS_ACTIVE', { value: '1' }], ['CLOUD_BUFFERED', { value: '1' }]]);
  assert.notEqual(!props.disabled.has('world0/deferred1'), isOn(macros, 'CLOUD_BUFFERED'));
});

test('every properties gating line has a matching include macro for all profiles and option sweeps', () => {
  const { sets, propsText, named, keyOptions } = optionSets();
  assert.ok(named.length >= 14, `the sweep names ${named.length} options`);
  const fails = [];
  let checks = 0;
  const unitCache = new Map();
  for (const s of sets) {
    for (const dim of DIMS) {
      const props = parseLines(propsText, s.values, dim);
      for (const pair of PAIRS) {
        if (!pair.dims.includes(dim)) continue;
        const key = pair.files.join(',') + '|' + dim + '|' + keyOptions.map(k => s.values[k]).join(',');
        let macros = unitCache.get(key);
        if (!macros) { macros = unitMacros(pair.files, s.values, dim); unitCache.set(key, macros); }
        if (pair.when && !pair.when(props, macros, dim)) continue;
        const [what, ok] = pair.check(props, macros, dim);
        checks++;
        if (!ok) fails.push(`${s.label}, dimension ${dim}: ${pair.title} (${what})`);
      }
    }
    if (unitCache.size > 3000) unitCache.clear();
  }
  assert.ok(checks > 1000, `only ${checks} checks ran`);
  assert.deepEqual([...new Set(fails)].slice(0, 12), []);
});

test('the cloud dev switches size their buffers and enable the march program in every combination', () => {
  const propsText = read('shaders.properties');
  const fails = [];
  for (const CLOUD_DEV_REPROJECT of [0, 1]) {
    for (const CLOUD_DEV_AMORTIZE of [0, 1]) {
      for (const CLOUDS_AMOUNT of [0, 1, 2, 3]) {
        for (const CLOUD_QUALITY of [0, 1, 2, 3]) {
          const values = { ...baseValues(), CLOUD_DEV_REPROJECT, CLOUD_DEV_AMORTIZE, CLOUDS_AMOUNT, CLOUD_QUALITY };
          const props = parseLines(propsText, values, 0);
          for (const pair of CLOUD_DEV_PAIRS) {
            const [what, ok] = pair.check(props, unitMacros(pair.files, values, 0), 0);
            if (!ok) fails.push(`${JSON.stringify({ CLOUD_DEV_REPROJECT, CLOUD_DEV_AMORTIZE, CLOUDS_AMOUNT, CLOUD_QUALITY })}: ${pair.title} (${what})`);
          }
        }
      }
    }
  }
  assert.deepEqual(fails.slice(0, 8), []);
});

test('every program and buffer gate in shaders.properties is covered by a pair', () => {
  const propsText = read('shaders.properties');
  const covered = new Set(['begin', 'deferred1', 'deferred3', 'deferred4', 'prepare', 'composite3', 'composite5', 'deferred', 'shadowcomp', 'shadowcomp1', 'shadowcomp2',
    'colortex4', 'colortex6', 'colortex7', 'colortex8', 'colortex9', 'colortex10', 'colortex12', 'colortex13',
    'deferred1_a', 'colortex14', 'colortex15']);
  const seenPrograms = new Set(), seenBuffers = new Set();
  for (const line of propsText.split(/\r?\n/)) {
    const pm = line.match(/^\s*program\.[\w-]+\/(\w+)\.enabled/);
    if (pm) seenPrograms.add(pm[1]);
    const bm = line.match(/^\s*size\.buffer\.(\w+)/);
    if (bm) seenBuffers.add(bm[1]);
    if (/^\s*(scale\.|size\.(?!buffer\.))/.test(line)) assert.fail(`unsupported gating line "${line.trim()}": add a pair`);
  }
  const missing = [...seenPrograms, ...seenBuffers].filter(n => !covered.has(n));
  assert.deepEqual(missing, [], 'add a pair for each new program enable line and size.buffer line');
});

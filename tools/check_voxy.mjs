import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { findBinary, packTree, preprocess, parseErrors, VARIANTS } from './check_glsl.mjs';
import { configurationsFor } from './lib/option_sets.mjs';

// Offline compile check for the Voxy fragment programs. Voxy builds them from the pack text plus its own header:
// the uniforms listed in voxy.json and the VoxyFragmentParameters struct. The pack must not declare those uniforms.
//   node tools/check_voxy.mjs [--variant deferred|forward] [--dim world0|world-1|world1] [--configs defaults|presets|sweep] [--verbose]
// --configs presets (the default) compiles with the defaults and with each preset.
// Exit code: 0 clean, 1 real errors, 2 setup problem or nothing to compile.
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const DIMS = ['world0', 'world-1', 'world1'];
const PROGRAMS = ['voxy_opaque.glsl', 'voxy_translucent.glsl'];

const UNIFORM_TYPES = {
  gbufferModelView: 'mat4', gbufferModelViewInverse: 'mat4', gbufferProjection: 'mat4', gbufferProjectionInverse: 'mat4',
  gbufferPreviousModelView: 'mat4', gbufferPreviousProjection: 'mat4', shadowModelView: 'mat4', shadowProjection: 'mat4',
  cameraPosition: 'vec3', previousCameraPosition: 'vec3', sunPosition: 'vec3', moonPosition: 'vec3', fogColor: 'vec3',
  skyColor: 'vec3', sunAngle: 'float', rainStrength: 'float', wetness: 'float', thunderStrength: 'float', near: 'float',
  far: 'float', viewWidth: 'float', viewHeight: 'float', frameTime: 'float', frameTimeCounter: 'float',
  frameCounter: 'int', blindness: 'float', darknessFactor: 'float', isEyeInWater: 'int', moonPhase: 'int', worldTime: 'int', worldDay: 'int',
};

// opaqueInputs feeds the fragment parameters from stage inputs, so an optimiser cannot fold branches away.
export function voxyHeader(dim, { shaders = path.join(ROOT, 'shaders'), opaqueInputs = false } = {}) {
  const inc = /#include\s+"([^"]+)"/.exec(fs.readFileSync(path.join(shaders, dim, 'voxy.json'), 'utf8'));
  const json = JSON.parse(fs.readFileSync(path.join(shaders, inc[1].replace(/^\//, '')), 'utf8'));
  const decls = (json.uniforms ?? []).map(u => {
    if (!UNIFORM_TYPES[u]) throw new Error(`${dim}/voxy.json: uniform ${u} has no type in tools/check_voxy.mjs`);
    return `uniform ${UNIFORM_TYPES[u]} ${u};`;
  });
  return [
    ...decls,
    'struct VoxyFragmentParameters { vec4 sampledColour; vec4 tinting; uint face; uint customId; vec2 lightMap; };',
    'void voxy_emitFragment(VoxyFragmentParameters parameters);',
    opaqueInputs
      ? 'in vec4 kxColour; in vec4 kxTint; flat in uint kxFace; flat in uint kxId; in vec2 kxLight; void main() { voxy_emitFragment(VoxyFragmentParameters(kxColour, kxTint, kxFace, kxId, kxLight)); }'
      : 'void main() { voxy_emitFragment(VoxyFragmentParameters(vec4(1.0), vec4(1.0), 0u, 0u, vec2(0.0))); }',
  ].join(' ');
}

export function checkVoxy({ bin, variants = VARIANTS, dims = DIMS, verbose = false, configs = configurationsFor('presets', ROOT) } = {}) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'solane_voxy_'));
  const results = [];
  try {
    for (const config of configs) {
      for (const variant of variants) {
        const tree = packTree(variant, { sets: config.sets, tmp });
        for (const dim of dims) {
          for (const prog of PROGRAMS) {
            const rel = `${dim}/${prog}`;
            if (!tree.has(rel)) continue;
            const label = `${variant}:${rel}${config.name === 'defaults' ? '' : ` [${config.name}]`}`;
            const pre = preprocess(rel, tree);
            const nl = pre.source.indexOf('\n');
            const src = pre.source.slice(0, nl + 1) + voxyHeader(dim) + '\n' + pre.source.slice(nl + 1);
            const file = path.join(tmp, `${config.name.replace(/\W/g, '_')}_${variant}_${dim}_${prog}.frag`);
            fs.writeFileSync(file, src);
            const r = spawnSync(bin, ['-S', 'frag', file], { encoding: 'utf8' });
            const errs = r.status === 0 ? [] : parseErrors(r.stdout + r.stderr, pre.files, rel);
            if (r.status !== 0 && !errs.length) errs.push({ file: rel, line: 0, msg: (r.stdout + r.stderr).trim().split(/\r?\n/).slice(0, 3).join(' / ') });
            if (verbose) console.log(`  ${r.status === 0 ? 'ok  ' : 'FAIL'} ${label}`);
            results.push({ label, errs });
          }
        }
      }
    }
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
  return results;
}

function main() {
  const argv = process.argv.slice(2);
  let variants = VARIANTS;
  let dims = DIMS;
  let verbose = false;
  let mode = 'presets';
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--variant') variants = [argv[++i]];
    else if (argv[i] === '--dim') dims = [argv[++i]];
    else if (argv[i] === '--configs') mode = argv[++i];
    else if (argv[i] === '--verbose') verbose = true;
    else { console.error(`unknown argument: ${argv[i]}`); process.exit(2); }
  }
  if (!variants.every(v => VARIANTS.includes(v))) { console.error(`--variant needs ${VARIANTS.join('|')}`); process.exit(2); }
  if (!dims.every(d => DIMS.includes(d))) { console.error(`--dim needs ${DIMS.join('|')}`); process.exit(2); }
  let configs;
  try { configs = configurationsFor(mode, ROOT); } catch (e) { console.error(e.message); process.exit(2); }
  let bin;
  try { bin = findBinary(); } catch (e) { console.error(e.message); process.exit(2); }
  let results;
  try { results = checkVoxy({ bin, variants, dims, verbose, configs }); } catch (e) { console.error(`SETUP ${e.message}`); process.exit(2); }
  if (!results.length) { console.error('no voxy programs to compile'); process.exit(2); }
  const groups = new Map();
  for (const r of results) for (const e of r.errs) {
    const k = `${e.file}:${e.line}: ${e.msg}`;
    if (!groups.has(k)) groups.set(k, []);
    groups.get(k).push(r.label);
  }
  for (const [k, labels] of [...groups].sort()) {
    console.log(`ERROR shaders/${k}\n      in ${labels.length} program(s): ${labels.slice(0, 3).join(', ')}${labels.length > 3 ? ', ...' : ''}`);
  }
  console.log(`done: ${results.length} voxy programs, ${groups.size} distinct errors`);
  process.exit(groups.size ? 1 : 0);
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) main();

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { walk } from '../check_glsl.mjs';

// What Iris reads outside the compiled code: render targets and const directives (also inside comments), layout
// qualifiers, the properties files, the option list and the textures.

const TARGETS = /\/\*\s*(RENDERTARGETS|DRAWBUFFERS)\s*:\s*([\d,\s]+?)\s*\*\//g;
const DIRECTIVE = /^\s*const\s+\w+\s+(colortex\d+\w+|shadowtex\w+|shadowcolor\w+|shadow[A-Z]\w+|generateShadowMipmap|workGroups\w*|noiseTextureResolution|sunPathRotation|ambientOcclusionLevel|wetnessHalflife|drynessHalflife|eyeBrightnessHalflife|centerDepthHalflife)\s*=/;
// glslang -E prints a pragma line without its spaces.
const BUFFER_DIRECTIVE = /^const[a-z0-9]*?(colortex|shadow|noiseTexture|sunPathRotation|ambientOcclusion|wetness|dryness|eyeBrightness|centerDepth|generateShadow|workGroups)/;

const squash = text => text.replace(/\s+/g, ' ').trim();

// Rewrites the comment forms into pragmas, which the preprocessor keeps and which respect #if.
export function markDirectives(source) {
  const marked = source
    .replace(TARGETS, (_, kind, list) => `\n#pragma kx ${kind} ${list.replace(/\s+/g, '')}\n`)
    .replace(/\/\*[\s\S]*?\*\//g, block => {
      const found = block.split(/\r?\n/).filter(l => DIRECTIVE.test(l));
      return found.map(l => `\n#pragma kx ${squash(l)}\n`).join('') || ' ';
    });
  return marked.split(/\r?\n/).map(l => (DIRECTIVE.test(l) ? `#pragma kx ${squash(l)}` : l)).join('\n');
}

export async function programMetadata(rel, { source, stage }, bin, glslang) {
  const { out } = await glslang(bin, ['-E', '--stdin', '-S', stage], markDirectives(source));
  const targets = [], buffers = [], layouts = [];
  for (const raw of out.split(/\r?\n/)) {
    const line = squash(raw);
    if (line.startsWith('#pragma kx')) {
      const body = line.slice('#pragma kx'.length).trim();
      (BUFFER_DIRECTIVE.test(body) ? buffers : targets).push(body);
    } else if (line.startsWith('#version') || line.startsWith('#extension')) layouts.push(line);
    else if (/\blayout\s*\(/.test(line)) layouts.push(line.replace(/\s*([(),=])\s*/g, '$1').replace(/\{.*$/, ''));
  }
  return { rel, dim: rel.split('/')[0], targets: targets.sort(), buffers, layouts: layouts.sort() };
}

const strip = (text, keep) => text.replace(/\\\r?\n/g, ' ').split(/\r?\n/).map(squash).filter(l => l && keep(l)).join('\n');
const PREPROCESSOR = /^#\s*(if|ifdef|ifndef|else|elif|endif|define|include)\b/;

export function packMetadata(root, programs) {
  const meta = new Map();
  const add = (key, value) => meta.set(key, value);
  const byDim = new Map();
  for (const p of programs) {
    if (p.targets.length) add(`targets ${p.rel}`, p.targets.join('; '));
    if (p.layouts.length) add(`layout ${p.rel}`, p.layouts.join('; '));
    // Iris applies a buffer directive to the whole dimension, so only the union per dimension matters.
    for (const d of p.buffers) byDim.set(p.dim, (byDim.get(p.dim) ?? new Set()).add(d));
  }
  for (const [dim, set] of byDim) add(`directives ${dim}`, [...set].sort().join('; '));
  const shaders = path.join(root, 'shaders');
  for (const f of walk(shaders)) {
    if (/\.(properties|lang|json)$/.test(f.rel)) {
      add(`file ${f.rel}`, strip(fs.readFileSync(f.full, 'utf8'), l => !l.startsWith('#') || PREPROCESSOR.test(l)));
    } else if (!/\.(glsl|vsh|fsh|gsh|csh)$/.test(f.rel)) {
      add(`file ${f.rel}`, crypto.createHash('sha1').update(fs.readFileSync(f.full)).digest('hex'));
    }
  }
  const settings = path.join(shaders, 'settings.glsl');
  if (fs.existsSync(settings)) {
    for (const m of fs.readFileSync(settings, 'utf8').matchAll(/^\s*#define\s+(\w+)\s+(\S+)\s*\/\/\s*(\[[^\]]*\])/gm)) {
      add(`option ${m[1]}`, `${m[2]} ${squash(m[3])}`);
    }
  }
  return meta;
}

export function diffMetadata(a, b) {
  const out = [];
  for (const key of new Set([...a.keys(), ...b.keys()])) {
    const x = a.get(key), y = b.get(key);
    if (x === y) continue;
    const name = key.startsWith('targets') ? `${key} (RENDERTARGETS)` : key;
    out.push(`${name}: ${x === undefined ? 'added' : y === undefined ? 'removed' : 'changed'}`);
  }
  return out.sort();
}

import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// Cloud noise for shaders/include/sky/clouds.glsl. All data is generated here from a seeded PRNG and is tileable.
//   node tools/gen_cloud_noise.mjs            write all files
//   node tools/gen_cloud_noise.mjs --check    compare with the files on disk (exit 1 on mismatch)
//   node tools/gen_cloud_noise.mjs --seed N   other seed (unsigned 32 bit integer)

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT_DIR = path.join(ROOT, 'shaders', 'textures');
const DEFAULT_SEED = 4242;

const SHAPE_N = 64;
const DETAIL_N = 32;

function parseArgs(argv) {
  const opts = { check: false, seed: DEFAULT_SEED };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--check') opts.check = true;
    else if (a === '--seed' || a.startsWith('--seed=')) {
      const v = a === '--seed' ? argv[++i] : a.slice('--seed='.length);
      if (v === undefined || !/^-?\d+$/.test(v)) throw new Error(`--seed needs an integer, got ${v}`);
      opts.seed = Number(v) >>> 0;
    } else throw new Error(`unknown argument: ${a}`);
  }
  return opts;
}

function mix32(x) {
  x = Math.imul(x ^ (x >>> 16), 0x85ebca6b);
  x = Math.imul(x ^ (x >>> 13), 0xc2b2ae35);
  return (x ^ (x >>> 16)) >>> 0;
}

function subSeed(seed, salt) {
  return mix32((seed + Math.imul(salt + 1, 0x9e3779b1)) >>> 0);
}

function makeRng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const wrap = (v, n) => ((v % n) + n) % n;
const fade = (t) => t * t * t * (t * (t * 6 - 15) + 10);

// Cell noise: 1 - distance to the nearest feature point (one point per cell, cells wrap), in cell units.
function worleyField(dims, freq, seed) {
  const [nx, ny, nz] = dims;
  const dim3 = nz > 1;
  const rng = makeRng(seed);
  const cells = freq * freq * (dim3 ? freq : 1);
  const pts = new Float64Array(cells * 3);
  for (let i = 0; i < pts.length; i++) pts[i] = rng();
  const out = new Float64Array(nx * ny * nz);
  for (let z = 0; z < nz; z++) {
    const pz = dim3 ? ((z + 0.5) / nz) * freq : 0;
    const cz = Math.floor(pz);
    for (let y = 0; y < ny; y++) {
      const py = ((y + 0.5) / ny) * freq;
      const cy = Math.floor(py);
      for (let x = 0; x < nx; x++) {
        const px = ((x + 0.5) / nx) * freq;
        const cx = Math.floor(px);
        let best = Infinity;
        for (let dz = dim3 ? -1 : 0; dz <= (dim3 ? 1 : 0); dz++) {
          for (let dy = -1; dy <= 1; dy++) {
            for (let dx = -1; dx <= 1; dx++) {
              const ci = (wrap(cz + dz, dim3 ? freq : 1) * freq + wrap(cy + dy, freq)) * freq + wrap(cx + dx, freq);
              const ex = cx + dx + pts[ci * 3] - px;
              const ey = cy + dy + pts[ci * 3 + 1] - py;
              const ez = dim3 ? cz + dz + pts[ci * 3 + 2] - pz : 0;
              const d = ex * ex + ey * ey + ez * ez;
              if (d < best) best = d;
            }
          }
        }
        out[(z * ny + y) * nx + x] = 1 - Math.min(Math.sqrt(best), 1);
      }
    }
  }
  return out;
}

// Gradient noise on a wrapping lattice with fx, fy, fz cells per axis (nz = 1 gives the 2D version).
function perlinField(dims, fx, fy, fz, seed) {
  const [nx, ny, nz] = dims;
  const dim3 = nz > 1;
  const rng = makeRng(seed);
  const lat = fx * fy * (dim3 ? fz : 1);
  const g = new Float64Array(lat * 3);
  for (let i = 0; i < lat; i++) {
    let a;
    let b;
    let c;
    let l;
    do {
      a = rng() * 2 - 1;
      b = rng() * 2 - 1;
      c = dim3 ? rng() * 2 - 1 : 0;
      l = Math.hypot(a, b, c);
    } while (l > 1 || l < 0.1);
    g[i * 3] = a / l;
    g[i * 3 + 1] = b / l;
    g[i * 3 + 2] = c / l;
  }
  const out = new Float64Array(nx * ny * nz);
  const nzl = dim3 ? fz : 1;
  for (let z = 0; z < nz; z++) {
    const pz = dim3 ? ((z + 0.5) / nz) * fz : 0;
    const iz = Math.floor(pz);
    const tz = pz - iz;
    for (let y = 0; y < ny; y++) {
      const py = ((y + 0.5) / ny) * fy;
      const iy = Math.floor(py);
      const ty = py - iy;
      for (let x = 0; x < nx; x++) {
        const px = ((x + 0.5) / nx) * fx;
        const ix = Math.floor(px);
        const tx = px - ix;
        let acc = 0;
        for (let cz = 0; cz < (dim3 ? 2 : 1); cz++) {
          for (let cy = 0; cy < 2; cy++) {
            for (let cx = 0; cx < 2; cx++) {
              const gi = (wrap(iz + cz, nzl) * fy + wrap(iy + cy, fy)) * fx + wrap(ix + cx, fx);
              const dx = tx - cx;
              const dy = ty - cy;
              const dz = dim3 ? tz - cz : 0;
              const dot = g[gi * 3] * dx + g[gi * 3 + 1] * dy + g[gi * 3 + 2] * dz;
              const wx = cx ? fade(tx) : 1 - fade(tx);
              const wy = cy ? fade(ty) : 1 - fade(ty);
              const wz = dim3 ? (cz ? fade(tz) : 1 - fade(tz)) : 1;
              acc += dot * wx * wy * wz;
            }
          }
        }
        out[(z * ny + y) * nx + x] = acc;
      }
    }
  }
  return out;
}

function stretch(a) {
  let lo = Infinity;
  let hi = -Infinity;
  for (let i = 0; i < a.length; i++) {
    if (a[i] < lo) lo = a[i];
    if (a[i] > hi) hi = a[i];
  }
  const span = hi - lo || 1;
  const out = new Float64Array(a.length);
  for (let i = 0; i < a.length; i++) out[i] = (a[i] - lo) / span;
  return out;
}

// Replaces values by their rank, so the histogram is flat: the share of texels above a threshold t is exactly 1 - t.
function equalize(a) {
  const idx = Array.from({ length: a.length }, (_, i) => i);
  idx.sort((p, q) => a[p] - a[q] || p - q);
  const out = new Float64Array(a.length);
  for (let r = 0; r < idx.length; r++) out[idx[r]] = (r + 0.5) / idx.length;
  return out;
}

function weighted(parts) {
  const n = parts[0][1].length;
  const out = new Float64Array(n);
  for (const [w, f] of parts) for (let i = 0; i < n; i++) out[i] += w * f[i];
  return out;
}

function perlinFbm(dims, f, octaves, seed, zf) {
  const parts = [];
  let amp = 1;
  for (let o = 0; o < octaves; o++) {
    parts.push([amp, perlinField(dims, f * 2 ** o, f * 2 ** o, zf ? zf * 2 ** o : f * 2 ** o, subSeed(seed, o))]);
    amp *= 0.5;
  }
  return stretch(weighted(parts));
}

const q8 = (v) => Math.max(0, Math.min(255, Math.round(v * 255)));

function interleave(channels) {
  const n = channels[0].length;
  const out = Buffer.alloc(n * 4);
  for (let c = 0; c < 4; c++) for (let i = 0; i < n; i++) out[i * 4 + c] = q8(channels[c][i]);
  return out;
}

// Voxel layout: index ((z * n + y) * n + x) * 4 + channel, x fastest, as glTexImage3D reads it.
function shapeChannels(seed) {
  const dims = [SHAPE_N, SHAPE_N, SHAPE_N];
  const w4 = stretch(worleyField(dims, 4, subSeed(seed, 10)));
  const w8 = stretch(worleyField(dims, 8, subSeed(seed, 11)));
  const w16 = stretch(worleyField(dims, 16, subSeed(seed, 12)));
  const wf = weighted([[0.625, w4], [0.25, w8], [0.125, w16]]);
  const p = perlinFbm(dims, 4, 3, subSeed(seed, 20));
  const pw = new Float64Array(p.length);
  for (let i = 0; i < p.length; i++) pw[i] = wf[i] + p[i] * (1 - wf[i]);
  return [stretch(pw), w4, w8, w16];
}

function detailChannels(seed) {
  const dims = [DETAIL_N, DETAIL_N, DETAIL_N];
  const w3 = stretch(worleyField(dims, 3, subSeed(seed, 30)));
  const w6 = stretch(worleyField(dims, 6, subSeed(seed, 31)));
  const w12 = stretch(worleyField(dims, 12, subSeed(seed, 32)));
  const p = perlinFbm(dims, 4, 2, subSeed(seed, 40));
  const billow = new Float64Array(p.length);
  for (let i = 0; i < p.length; i++) billow[i] = 1 - Math.abs(2 * p[i] - 1);
  return [w3, w6, w12, stretch(billow)];
}

function sha256(buf) {
  return createHash('sha256').update(buf).digest('hex');
}

function generateAll(seed) {
  const shape = shapeChannels(seed);
  const detail = detailChannels(seed);
  const jobs = [
    ['cloud_shape.bin', () => interleave(shape)],
    ['cloud_detail.bin', () => interleave(detail)],
  ];
  return jobs.map(([name, fn]) => {
    const t0 = Date.now();
    const data = fn();
    return { name, data, ms: Date.now() - t0 };
  });
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  const files = generateAll(opts.seed);
  if (opts.check) {
    let bad = 0;
    for (const f of files) {
      const target = path.join(OUT_DIR, f.name);
      const mem = sha256(f.data);
      const disk = existsSync(target) ? sha256(readFileSync(target)) : 'missing';
      const ok = mem === disk;
      if (!ok) bad++;
      console.log(`${ok ? 'OK      ' : 'MISMATCH'} ${f.name} ${mem}${ok ? '' : ` disk=${disk}`}`);
    }
    if (bad) process.exit(1);
    return;
  }
  mkdirSync(OUT_DIR, { recursive: true });
  let total = 0;
  for (const f of files) {
    writeFileSync(path.join(OUT_DIR, f.name), f.data);
    total += f.data.length;
    console.log(`${f.name}  ${f.data.length} bytes  sha256 ${sha256(f.data)}  (${f.ms} ms)`);
  }
  console.log(`total ${total} bytes`);
}

main();

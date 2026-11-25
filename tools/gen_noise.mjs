import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { encodePng } from './lib/png.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT_DIR = path.join(ROOT, 'shaders', 'textures');
const DEFAULT_SEED = 1337;

const BLUE_SIZE = 256;
const BLUE_SIGMA = 1.5;
const MOON_TILE = 128;
const MOON_COLS = 4;
const MOON_ROWS = 2;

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

// Tournament tree over a key array. Ties resolve to the lowest index so results are deterministic.
class ArgMinTree {
  constructor(keys) {
    let size = 1;
    while (size < keys.length) size <<= 1;
    this.size = size;
    this.keys = new Float64Array(size).fill(Infinity);
    this.keys.set(keys);
    this.t = new Int32Array(2 * size);
    for (let i = 0; i < size; i++) this.t[size + i] = i;
    for (let p = size - 1; p >= 1; p--) this.t[p] = this.better(this.t[2 * p], this.t[2 * p + 1]);
  }

  better(a, b) {
    const ka = this.keys[a];
    const kb = this.keys[b];
    return ka < kb || (ka === kb && a < b) ? a : b;
  }

  set(i, key) {
    this.keys[i] = key;
    const t = this.t;
    let p = (this.size + i) >> 1;
    while (p >= 1) {
      const w = this.better(t[2 * p], t[2 * p + 1]);
      // An unchanged winner other than i has an unchanged key, so no ancestor can change.
      if (w === t[p] && w !== i) break;
      t[p] = w;
      p >>= 1;
    }
  }

  argmin() {
    return this.t[1];
  }
}

function voidAndCluster(n, sigma, seed) {
  const total = n * n;
  const radius = Math.ceil(5 * sigma);
  const kdx = [];
  const kdy = [];
  const kw = [];
  for (let dy = -radius; dy <= radius; dy++) {
    for (let dx = -radius; dx <= radius; dx++) {
      const d2 = dx * dx + dy * dy;
      if (d2 > radius * radius) continue;
      kdx.push(dx);
      kdy.push(dy);
      kw.push(Math.exp(-d2 / (2 * sigma * sigma)));
    }
  }
  const kn = kw.length;

  const rng = makeRng(seed);
  const bits = new Uint8Array(total);
  const energy = new Float64Array(total);
  let treeOnes;
  let treeZeros;

  const rebuild = () => {
    energy.fill(0);
    for (let idx = 0; idx < total; idx++) {
      if (!bits[idx]) continue;
      const x = idx % n;
      const y = (idx - x) / n;
      for (let k = 0; k < kn; k++) {
        energy[((y + kdy[k] + n) % n) * n + ((x + kdx[k] + n) % n)] += kw[k];
      }
    }
    const ko = new Float64Array(total);
    const kz = new Float64Array(total);
    for (let i = 0; i < total; i++) {
      ko[i] = bits[i] ? -energy[i] : Infinity;
      kz[i] = bits[i] ? Infinity : energy[i];
    }
    treeOnes = new ArgMinTree(ko);
    treeZeros = new ArgMinTree(kz);
  };

  const flip = (idx, value) => {
    bits[idx] = value;
    const sign = value ? 1 : -1;
    const x = idx % n;
    const y = (idx - x) / n;
    for (let k = 0; k < kn; k++) {
      const j = ((y + kdy[k] + n) % n) * n + ((x + kdx[k] + n) % n);
      const e = (energy[j] += sign * kw[k]);
      treeOnes.set(j, bits[j] ? -e : Infinity);
      treeZeros.set(j, bits[j] ? Infinity : e);
    }
  };

  const initialOnes = Math.floor(total / 10);
  let placed = 0;
  while (placed < initialOnes) {
    const i = Math.floor(rng() * total);
    if (!bits[i]) {
      bits[i] = 1;
      placed++;
    }
  }
  rebuild();

  for (let iter = 0; iter < 4 * total; iter++) {
    const tight = treeOnes.argmin();
    flip(tight, 0);
    const hole = treeZeros.argmin();
    if (hole === tight) {
      flip(tight, 1);
      break;
    }
    flip(hole, 1);
  }

  const snapshot = bits.slice();
  const rank = new Uint32Array(total);
  for (let r = initialOnes - 1; r >= 0; r--) {
    const p = treeOnes.argmin();
    rank[p] = r;
    flip(p, 0);
  }
  bits.set(snapshot);
  rebuild();
  for (let r = initialOnes; r < total; r++) {
    const q = treeZeros.argmin();
    rank[q] = r;
    flip(q, 1);
  }

  const out = new Uint8Array(total);
  for (let i = 0; i < total; i++) out[i] = Math.floor((rank[i] * 256) / total);
  return out;
}

function genBlueNoise(seed) {
  const gray = voidAndCluster(BLUE_SIZE, BLUE_SIGMA, subSeed(seed, 0));
  const rgb = new Uint8Array(gray.length * 3);
  for (let i = 0; i < gray.length; i++) rgb[3 * i] = rgb[3 * i + 1] = rgb[3 * i + 2] = gray[i];
  return encodePng(BLUE_SIZE, BLUE_SIZE, 3, rgb);
}

function genBlueNoiseRgba(seed) {
  const rgba = new Uint8Array(BLUE_SIZE * BLUE_SIZE * 4);
  for (let c = 0; c < 4; c++) {
    const g = voidAndCluster(BLUE_SIZE, BLUE_SIGMA, subSeed(seed, 1 + c));
    for (let i = 0; i < g.length; i++) rgba[4 * i + c] = g[i];
  }
  return encodePng(BLUE_SIZE, BLUE_SIZE, 4, rgba);
}

function smoothstep(a, b, x) {
  const t = Math.min(Math.max((x - a) / (b - a), 0), 1);
  return t * t * (3 - 2 * t);
}

function genMoonPhases(seed) {
  const rng = makeRng(subSeed(seed, 200));
  const lattice = 64;
  const grid = new Float64Array(lattice * lattice);
  for (let i = 0; i < grid.length; i++) grid[i] = rng();
  const g = (a, b) => grid[(((b % lattice) + lattice) % lattice) * lattice + (((a % lattice) + lattice) % lattice)];
  const vnoise = (x, y) => {
    const xi = Math.floor(x);
    const yi = Math.floor(y);
    const fx = x - xi;
    const fy = y - yi;
    const sx = fx * fx * (3 - 2 * fx);
    const sy = fy * fy * (3 - 2 * fy);
    const top = g(xi, yi) + (g(xi + 1, yi) - g(xi, yi)) * sx;
    const bot = g(xi, yi + 1) + (g(xi + 1, yi + 1) - g(xi, yi + 1)) * sx;
    return top + (bot - top) * sy;
  };

  const craters = [];
  for (let i = 0; i < 48; i++) {
    const a = rng() * Math.PI * 2;
    const d = Math.sqrt(rng()) * 0.95;
    craters.push({ x: Math.cos(a) * d, y: Math.sin(a) * d, r: 0.025 + 0.1 * rng() * rng() });
  }

  const albedo = (x, y) => {
    let a = 0.62;
    a += 0.22 * (vnoise(x * 2.2 + 8, y * 2.2 + 8) - 0.5);
    a -= 0.2 * smoothstep(0.52, 0.72, vnoise(x * 1.3 + 31, y * 1.3 + 17));
    a += 0.1 * (vnoise(x * 9 + 3, y * 9 + 5) - 0.5);
    for (const c of craters) {
      const d = Math.hypot(x - c.x, y - c.y) / c.r;
      if (d < 1) a -= 0.16 * (1 - d * d);
      else if (d < 1.25) a += 0.08 * (1 - (d - 1) / 0.25);
    }
    return Math.min(Math.max(a, 0), 1);
  };

  const w = MOON_TILE * MOON_COLS;
  const h = MOON_TILE * MOON_ROWS;
  const px = new Uint8Array(w * h * 4);
  const earthshine = 0.035;
  for (let k = 0; k < MOON_COLS * MOON_ROWS; k++) {
    const ox = (k % MOON_COLS) * MOON_TILE;
    const oy = Math.floor(k / MOON_COLS) * MOON_TILE;
    const ang = (-k * Math.PI) / 4;
    const lx = Math.sin(ang);
    const lz = Math.cos(ang);
    for (let j = 0; j < MOON_TILE; j++) {
      for (let i = 0; i < MOON_TILE; i++) {
        const x = ((i + 0.5) / MOON_TILE) * 2 - 1;
        const y = ((j + 0.5) / MOON_TILE) * 2 - 1;
        const r = Math.hypot(x, y);
        const cover = Math.min(Math.max((1 - r) * (MOON_TILE / 2), 0), 1);
        if (cover <= 0) continue;
        const nz = Math.sqrt(Math.max(1 - r * r, 0));
        const ndl = x * lx + nz * lz;
        const lit = smoothstep(-0.04, 0.06, ndl) * (0.35 + 0.65 * Math.min(Math.max(ndl, 0) * 1.4, 1));
        const a = albedo(x, y);
        const v = Math.min(a * lit + earthshine * a, 1);
        const o = ((oy + j) * w + ox + i) * 4;
        px[o] = Math.round(v * 255);
        px[o + 1] = Math.round(v * 0.975 * 255);
        px[o + 2] = Math.round(v * 0.93 * 255);
        px[o + 3] = Math.round(cover * 255);
      }
    }
  }
  return encodePng(w, h, 4, px);
}

function sha256(buf) {
  return createHash('sha256').update(buf).digest('hex');
}

function generateAll(seed) {
  const jobs = [
    ['blue_noise.png', genBlueNoise],
    ['blue_noise_rgba.png', genBlueNoiseRgba],
    ['moon_phases.png', genMoonPhases],
  ];
  return jobs.map(([name, fn]) => {
    const t0 = Date.now();
    const data = fn(seed);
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
  for (const f of files) {
    writeFileSync(path.join(OUT_DIR, f.name), f.data);
    console.log(`${f.name}  ${f.data.length} bytes  sha256 ${sha256(f.data)}  (${f.ms} ms)`);
  }
}

main();

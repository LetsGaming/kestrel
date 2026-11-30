import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { zipDir } from './lib/zip.mjs';

const root = path.resolve(import.meta.dirname, '..');
const USAGE = 'usage: node tools/pack_release.mjs [--version <x.y.z>] [--force]';

const argv = process.argv.slice(2);
let version = null, force = false;
for (let i = 0; i < argv.length; i++) {
  if (argv[i] === '--force') force = true;
  else if (argv[i] === '--version' && argv[i + 1]) version = argv[++i];
  else { console.error(USAGE); process.exit(2); }
}

if (!version) {
  const pj = path.join(root, 'package.json');
  if (fs.existsSync(pj)) version = JSON.parse(fs.readFileSync(pj, 'utf8')).version;
}
if (!version) {
  const r = spawnSync('git', ['describe', '--tags', '--always'], { cwd: root, encoding: 'utf8' });
  version = r.status === 0 ? r.stdout.trim() : 'dev';
}
if (!/^[\w.+-]+$/.test(version)) { console.error('bad version: ' + version); process.exit(2); }

const src = path.join(root, 'shaders');
if (!fs.existsSync(path.join(src, 'shaders.properties'))) { console.error('shaders/shaders.properties missing'); process.exit(2); }

const outZip = path.join(root, 'dist', `kestrel-${version}.zip`);
if (fs.existsSync(outZip) && !force) { console.error(`${outZip} exists, use --force to overwrite`); process.exit(1); }
fs.mkdirSync(path.dirname(outZip), { recursive: true });

// The zip root holds a shaders/ folder and the license, which has to travel with the pack.
const stage = fs.mkdtempSync(path.join(os.tmpdir(), 'kestrel_pack_'));
try {
  fs.cpSync(src, path.join(stage, 'shaders'), { recursive: true });
  fs.copyFileSync(path.join(root, 'LICENSE'), path.join(stage, 'LICENSE'));
  const n = zipDir(stage, outZip);
  const buf = fs.readFileSync(outZip);
  console.log(`${outZip}: ${n} files, ${buf.length} bytes`);
  console.log('sha256 ' + crypto.createHash('sha256').update(buf).digest('hex'));
} finally {
  fs.rmSync(stage, { recursive: true, force: true });
}

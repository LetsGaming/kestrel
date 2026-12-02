import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';
import { zipDir } from './lib/zip.mjs';

// Builds dist/solane-<version>.zip from the working tree: the shaders/ folder and the license.
//   node tools/pack_release.mjs [--version <x.y.z>] [--force]
// A tree with edits under shaders/ or in LICENSE gives solane-<version>-dirty.zip, so a zip never claims a commit it does not match.
const root = path.resolve(import.meta.dirname, '..');
const USAGE = 'usage: node tools/pack_release.mjs [--version <x.y.z>] [--force]';
const git = args => spawnSync('git', args, { cwd: root, encoding: 'utf8' });

export function parseArgs(argv) {
  const out = { version: null, force: false };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--force') out.force = true;
    else if (argv[i] === '--version') {
      if (!argv[i + 1] || argv[i + 1].startsWith('--')) throw new Error('--version needs a value');
      out.version = argv[++i];
    } else throw new Error(USAGE);
  }
  return out;
}

// package.json first, then the git tag without its leading v (the workflow names the zip by the tag the same way).
export function defaultVersion(run = git, packageVersion = readPackageVersion()) {
  if (packageVersion) return packageVersion;
  const r = run(['describe', '--tags', '--always']);
  return r.status === 0 ? r.stdout.trim().replace(/^v/, '') : 'dev';
}

function readPackageVersion() {
  const pj = path.join(root, 'package.json');
  return fs.existsSync(pj) ? JSON.parse(fs.readFileSync(pj, 'utf8')).version ?? null : null;
}

export function isDirty(run = git) {
  const r = run(['status', '--porcelain', '--', 'shaders', 'LICENSE']);
  if (r.error || r.status !== 0) throw new Error(`git status failed: ${r.error?.message ?? (r.stderr || '').trim()}`);
  return r.stdout.trim().length > 0;
}

export const zipName = (version, dirty) => `solane-${version}${dirty ? '-dirty' : ''}.zip`;

function main() {
  let args;
  try { args = parseArgs(process.argv.slice(2)); } catch (e) { console.error(e.message); process.exit(2); }
  const version = args.version ?? defaultVersion();
  if (!/^[\w.+-]+$/.test(version)) { console.error('bad version: ' + version); process.exit(2); }

  const src = path.join(root, 'shaders');
  if (!fs.existsSync(path.join(src, 'shaders.properties'))) { console.error('shaders/shaders.properties missing'); process.exit(2); }

  let dirty;
  try { dirty = isDirty(); } catch (e) { console.error(e.message); process.exit(2); }
  if (dirty) console.warn('warning: edits that are not committed are in the zip; it is named -dirty');

  const outZip = path.join(root, 'dist', zipName(version, dirty));
  if (fs.existsSync(outZip) && !args.force) { console.error(`${outZip} exists, use --force to overwrite`); process.exit(1); }
  fs.mkdirSync(path.dirname(outZip), { recursive: true });

  // The zip root holds a shaders/ folder and the license, which has to travel with the pack.
  const stage = fs.mkdtempSync(path.join(os.tmpdir(), 'solane_pack_'));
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
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) main();

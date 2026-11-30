// Guards the release zip: a zip made with `git archive` only holds tracked files. This check fails when a file the pack
// needs is missing, untracked or ignored.
//   node tools/check_pack_files.mjs [--zip <zip file>]
// 0. Every raw TEXTURE_3D entry needs a .mcmeta with clamp false.
// 1. Every `texture.*` entry of shaders/shaders.properties must exist and be tracked.
// 2. No file under shaders/ may be untracked or ignored (it would be missing from a git archive zip).
// 3. With --zip, the zip must contain the license, every tracked file under shaders/ and every referenced texture.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(import.meta.dirname, '..');
const git = args => spawnSync('git', args, { cwd: root, encoding: 'utf8', timeout: 30000 }).stdout.split(/\r?\n/).filter(Boolean);
const problems = [];

const props = fs.readFileSync(path.join(root, 'shaders', 'shaders.properties'), 'utf8');
const referenced = [...props.matchAll(/^\s*texture\.[A-Za-z0-9_.]+\s*=\s*(\S+)/gm)].map(m => 'shaders/' + m[1].replace(/^\.?\//, ''));
const tracked = new Set(git(['ls-files', 'shaders']));

// Raw 3D textures default to clamp wrap in Iris. Tileable noise needs `<file>.mcmeta` with "clamp": false.
for (const m of props.matchAll(/^\s*texture\.[A-Za-z0-9_.]+\s*=\s*(\S+)\s+TEXTURE_3D/gm)) {
  const meta = path.join(root, 'shaders', m[1].replace(/^\.?\//, '') + '.mcmeta');
  let ok = false;
  try { ok = JSON.parse(fs.readFileSync(meta, 'utf8'))?.texture?.clamp === false; } catch { /* reported below */ }
  if (!ok) problems.push(`3D texture ${m[1]} needs a .mcmeta with {"texture":{"clamp":false}} (Iris clamps raw textures by default)`);
}
for (const f of referenced) {
  if (!fs.existsSync(path.join(root, f))) problems.push(`referenced texture is missing: ${f}`);
  else if (!tracked.has(f)) problems.push(`referenced texture is not tracked by git (a git archive zip will lack it): ${f}`);
}
for (const f of git(['ls-files', '-o', 'shaders'])) problems.push(`untracked file under shaders/: ${f}`);
for (const f of git(['ls-files', '-o', '-i', '--exclude-standard', 'shaders'])) problems.push(`ignored file under shaders/ (not in a git archive zip): ${f}`);

const zipIdx = process.argv.indexOf('--zip');
if (zipIdx > 0) {
  const zip = path.resolve(process.argv[zipIdx + 1]);
  const psList = `Add-Type -AssemblyName System.IO.Compression.FileSystem; $z=[IO.Compression.ZipFile]::OpenRead('${zip.replace(/'/g, "''")}'); try { $z.Entries | ForEach-Object { $_.FullName } } finally { $z.Dispose() }`;
  const list = process.platform === 'win32'
    ? spawnSync('powershell', ['-NoProfile', '-Command', psList], { encoding: 'utf8', timeout: 30000 })
    : spawnSync('unzip', ['-Z1', zip], { encoding: 'utf8', timeout: 30000 });
  if (list.status !== 0) problems.push(`cannot list the zip: ${(list.stderr || '').trim()}`);
  else {
    const entries = new Set(list.stdout.split(/\r?\n/).filter(Boolean).map(e => e.replace(/\\/g, '/').replace(/^shaders\//, '')));
    if (!entries.has('LICENSE')) problems.push('zip lacks LICENSE');
    for (const f of new Set([...tracked, ...referenced])) {
      const rel = f.replace(/^shaders\//, '');
      if (!entries.has(rel)) problems.push(`zip lacks ${rel}`);
    }
  }
}

if (problems.length) {
  console.error(`check_pack_files: ${problems.length} problem(s)`);
  for (const p of problems) console.error('  ' + p);
  process.exit(1);
}
console.log(`check_pack_files: ok (${referenced.length} referenced texture(s), ${tracked.size} tracked files${zipIdx > 0 ? ', zip checked' : ''})`);

// Guards the release zip: a zip made with `git archive` only holds tracked files. This check fails when a file the pack
// needs is missing, untracked or ignored.
//   node tools/check_pack_files.mjs [--zip <zip file>]
// 0. Every raw TEXTURE_3D entry needs a .mcmeta with clamp false.
// 1. Every `texture.*` entry of shaders/shaders.properties must exist and be tracked.
// 2. No file under shaders/ may be untracked or ignored (it would be missing from a git archive zip).
// 3. With --zip, the zip must hold exactly the license and every tracked file under shaders/ (with its shaders/ folder).
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const root = path.resolve(import.meta.dirname, '..');

// Output lines of a git command. A failed call throws, so it never reads as "no files".
export function gitList(args, run = a => spawnSync('git', a, { cwd: root, encoding: 'utf8', timeout: 30000 })) {
  const r = run(args);
  if (r.error || r.status !== 0) throw new Error(`git ${args.join(' ')} failed: ${r.error?.message ?? (r.stderr || '').trim() ?? `status ${r.status}`}`);
  return r.stdout.split(/\r?\n/).filter(Boolean);
}

// The zip entries (names, as listed) against the expected entry names. Directory entries are ignored.
export function zipProblems(names, expected) {
  const entries = new Set(names.map(e => e.replace(/\\/g, '/')).filter(e => !e.endsWith('/')));
  const want = new Set(expected);
  const problems = [];
  for (const e of want) if (!entries.has(e)) problems.push(`zip lacks ${e}`);
  for (const e of entries) if (!want.has(e)) problems.push(`unexpected entry ${e}`);
  return problems;
}

function listZip(zip) {
  const psList = `Add-Type -AssemblyName System.IO.Compression.FileSystem; $z=[IO.Compression.ZipFile]::OpenRead('${zip.replace(/'/g, "''")}'); try { $z.Entries | ForEach-Object { $_.FullName } } finally { $z.Dispose() }`;
  const list = process.platform === 'win32'
    ? spawnSync('powershell', ['-NoProfile', '-Command', psList], { encoding: 'utf8', timeout: 30000 })
    : spawnSync('unzip', ['-Z1', zip], { encoding: 'utf8', timeout: 30000 });
  if (list.error || list.status !== 0) throw new Error(`cannot list the zip: ${list.error?.message ?? (list.stderr || '').trim()}`);
  return list.stdout.split(/\r?\n/).filter(Boolean);
}

function main() {
  const zipIdx = process.argv.indexOf('--zip');
  if (zipIdx > 0 && (!process.argv[zipIdx + 1] || process.argv[zipIdx + 1].startsWith('--'))) {
    console.error('check_pack_files: --zip needs the path of a zip file');
    process.exit(2);
  }
  const problems = [];
  let tracked;
  let untracked;
  let ignored;
  try {
    tracked = new Set(gitList(['ls-files', 'shaders']));
    untracked = gitList(['ls-files', '-o', 'shaders']);
    ignored = gitList(['ls-files', '-o', '-i', '--exclude-standard', 'shaders']);
  } catch (e) {
    console.error(`check_pack_files: ${e.message}`);
    process.exit(2);
  }

  const props = fs.readFileSync(path.join(root, 'shaders', 'shaders.properties'), 'utf8');
  const referenced = [...props.matchAll(/^\s*texture\.[A-Za-z0-9_.]+\s*=\s*(\S+)/gm)].map(m => 'shaders/' + m[1].replace(/^\.?\//, ''));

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
  for (const f of untracked) problems.push(`untracked file under shaders/: ${f}`);
  for (const f of ignored) problems.push(`ignored file under shaders/ (not in a git archive zip): ${f}`);

  if (zipIdx > 0) {
    try {
      problems.push(...zipProblems(listZip(path.resolve(process.argv[zipIdx + 1])), ['LICENSE', ...new Set([...tracked, ...referenced])]));
    } catch (e) {
      problems.push(e.message);
    }
  }

  if (problems.length) {
    console.error(`check_pack_files: ${problems.length} problem(s)`);
    for (const p of problems) console.error('  ' + p);
    process.exit(1);
  }
  console.log(`check_pack_files: ok (${referenced.length} referenced texture(s), ${tracked.size} tracked files${zipIdx > 0 ? ', zip checked' : ''})`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) main();

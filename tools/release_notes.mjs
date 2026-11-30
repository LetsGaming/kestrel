import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// Prints the release notes of a version: the Highlights of its CHANGELOG.md section and a link to the full list.
//   node tools/release_notes.mjs --version 1.0.0 [--url URL_OF_CHANGELOG]
export function releaseNotes(changelog, version, url) {
  const lines = changelog.split(/\r?\n/);
  const start = lines.findIndex(l => l === `## ${version}` || l.startsWith(`## ${version} `));
  if (start < 0) throw new Error(`CHANGELOG.md has no section for ${version}`);
  const next = lines.findIndex((l, i) => i > start && l.startsWith('## '));
  const section = lines.slice(start + 1, next < 0 ? lines.length : next);
  const head = section.indexOf('### Highlights');
  if (head < 0) throw new Error(`the section for ${version} has no "### Highlights"`);
  const end = section.findIndex((l, i) => i > head && l.startsWith('### '));
  const highlights = section.slice(head + 1, end < 0 ? section.length : end).join('\n').trim();
  if (!highlights) throw new Error(`the Highlights of ${version} are empty`);
  return `${highlights}\n\nPut the zip in \`.minecraft/shaderpacks/\` and do not unzip it.\n\nEvery change: ${url}\n`;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const arg = key => (process.argv.includes(key) ? process.argv[process.argv.indexOf(key) + 1] : undefined);
  const version = arg('--version');
  if (!version) {
    console.error('usage: node tools/release_notes.mjs --version <x.y.z> [--url <changelog url>]');
    process.exit(2);
  }
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
  try {
    process.stdout.write(releaseNotes(fs.readFileSync(path.join(root, 'CHANGELOG.md'), 'utf8'), version, arg('--url') ?? 'CHANGELOG.md'));
  } catch (e) {
    console.error(e.message);
    process.exit(1);
  }
}

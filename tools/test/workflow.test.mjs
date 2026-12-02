import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const file = path.resolve(import.meta.dirname, '..', '..', '.github', 'workflows', 'release.yml');
const text = fs.readFileSync(file, 'utf8');

// What the release workflow must keep: every action pinned to a commit, write access only for the publish job, and the
// pack checked by the same command as on a developer machine.
function problems(yml) {
  const out = [];
  for (const m of yml.matchAll(/^\s*-?\s*uses:\s*(\S+)/gm)) {
    if (!/@[0-9a-f]{40}$/.test(m[1])) out.push(`action not pinned to a commit: ${m[1]}`);
  }
  const writes = [...yml.matchAll(/contents:\s*write/g)].length;
  if (writes !== 1) out.push(`contents: write appears ${writes} times, expected once`);
  const publish = yml.slice(yml.indexOf('\n  publish:'));
  if (!/permissions:\s*\n\s*contents:\s*write/.test(publish)) out.push('contents: write is not in the publish job');
  if (!/^permissions:\s*\n\s*contents:\s*read/m.test(yml)) out.push('the workflow default is not contents: read');
  if (!/run:\s*npm run check\s*$/m.test(yml)) out.push('the pack is not checked with npm run check');
  return out;
}

test('the release workflow keeps its rules', () => {
  assert.deepEqual(problems(text), []);
});

test('the rules catch a moving tag, wide write access and a copied check list', () => {
  assert.match(problems(text.replace(/actions\/checkout@[0-9a-f]{40}/, 'actions/checkout@v7')).join('\n'), /not pinned/);
  assert.match(problems(text.replace('contents: read', 'contents: write')).join('\n'), /contents: write appears 2 times/);
  assert.match(problems(text.replace('run: npm run check', 'run: node tools/check_glsl.mjs')).join('\n'), /npm run check/);
});

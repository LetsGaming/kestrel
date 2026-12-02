import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { releaseNotes } from '../release_notes.mjs';

const root = path.resolve(import.meta.dirname, '..', '..');
const node = args => spawnSync(process.execPath, args, { cwd: root, encoding: 'utf8' });

const LOG = `# Changelog

## Unreleased

## 1.2.0 - 2030-01-02

### Highlights
- A new thing.

### Fixed
- A detail.

## 1.1.0 - 2029-01-01

### Highlights
- An old thing.
`;

test('the release notes hold the highlights of that version only', () => {
  const notes = releaseNotes(LOG, '1.2.0', 'https://example.test/log');
  assert.match(notes, /A new thing/);
  assert.doesNotMatch(notes, /A detail|An old thing/);
  assert.match(notes, /https:\/\/example\.test\/log/);
});

test('a version without a section or without highlights fails', () => {
  assert.throws(() => releaseNotes(LOG, '1.3.0', 'x'), /no section/);
  assert.throws(() => releaseNotes(LOG.replace('### Highlights\n- A new thing.', ''), '1.2.0', 'x'), /Highlights/);
});

test('the release zip holds the license next to the shaders', () => {
  // A tree with uncommitted edits gives solane-0.0.0-test-dirty.zip, so the name is read from the output.
  const built = node(['tools/pack_release.mjs', '--version', '0.0.0-test', '--force']);
  assert.equal(built.status, 0, built.stderr);
  const zip = built.stdout.match(/^(.+solane-0\.0\.0-test(?:-dirty)?\.zip):/m)[1];
  try {
    const checked = node(['tools/check_pack_files.mjs', '--zip', zip]);
    assert.equal(checked.status, 0, checked.stderr);
    const bytes = fs.readFileSync(zip);
    assert.ok(bytes.includes(Buffer.from('LICENSE')), 'LICENSE entry missing');
  } finally {
    fs.rmSync(zip, { force: true });
  }
});

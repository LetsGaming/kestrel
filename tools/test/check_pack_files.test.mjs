import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import path from 'node:path';
import { gitList, zipProblems } from '../check_pack_files.mjs';
import { compareNames } from '../lib/zip.mjs';

const repo = path.resolve(import.meta.dirname, '..', '..');
const expected = ['LICENSE', 'shaders/a.glsl', 'shaders/world0/b.png'];

test('a zip with exactly the license and the tracked shader files passes', () => {
  assert.deepEqual(zipProblems(expected, expected), []);
  assert.deepEqual(zipProblems([...expected, 'shaders/', 'shaders/world0/'], expected), [], 'directory entries do not count');
});

test('backslash entry names are read like slashes', () => {
  assert.deepEqual(zipProblems(['LICENSE', 'shaders\\a.glsl', 'shaders\\world0\\b.png'], expected), []);
});

test('a flat zip, with the shader files at the root, fails', () => {
  const problems = zipProblems(['LICENSE', 'a.glsl', 'world0/b.png'], expected).join('\n');
  assert.match(problems, /lacks shaders\/a\.glsl/);
  assert.match(problems, /unexpected entry a\.glsl/);
});

test('a missing file and an extra file fail', () => {
  const problems = zipProblems(['LICENSE', 'shaders/a.glsl', 'shaders/extra.txt'], expected).join('\n');
  assert.match(problems, /lacks shaders\/world0\/b\.png/);
  assert.match(problems, /unexpected entry shaders\/extra\.txt/);
  assert.match(zipProblems(['shaders/a.glsl', 'shaders/world0/b.png'], expected).join('\n'), /lacks LICENSE/);
});

test('a failed git call is an error, not an empty list', () => {
  assert.deepEqual(gitList(['ls-files'], () => ({ status: 0, stdout: 'a\n\nb\n' })), ['a', 'b']);
  assert.throws(() => gitList(['ls-files'], () => ({ status: 128, stdout: '', stderr: 'fatal: not a git repository' })), /not a git repository/);
  assert.throws(() => gitList(['ls-files'], () => ({ error: new Error('spawn git ENOENT'), stdout: '' })), /ENOENT/);
});

test('--zip without a file name exits with 2', () => {
  const r = spawnSync(process.execPath, ['tools/check_pack_files.mjs', '--zip'], { cwd: repo, encoding: 'utf8' });
  assert.equal(r.status, 2);
  assert.match(r.stderr, /--zip needs/);
});

test('zip entries are ordered by code unit, the same under every locale', () => {
  assert.ok(compareNames('aa', 'ab') < 0);
  assert.ok(compareNames('Z', 'a') < 0);
  assert.deepEqual(['taa.fsh', 'fxaa.fsh', 'aa', 'ab', 'z'].sort(compareNames), ['aa', 'ab', 'fxaa.fsh', 'taa.fsh', 'z']);
});

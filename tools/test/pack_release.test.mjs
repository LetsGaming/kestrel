import { test } from 'node:test';
import assert from 'node:assert/strict';
import { defaultVersion, isDirty, parseArgs, zipName } from '../pack_release.mjs';

test('--version needs a value and does not take the next flag as its value', () => {
  assert.throws(() => parseArgs(['--version', '--force']), /--version needs/);
  assert.throws(() => parseArgs(['--version']), /--version needs/);
  assert.deepEqual(parseArgs(['--version', '1.0.0', '--force']), { version: '1.0.0', force: true });
  assert.deepEqual(parseArgs([]), { version: null, force: false });
  assert.throws(() => parseArgs(['--nope']), /usage/);
});

test('without --version a tag gives the number, like the workflow does', () => {
  const git = out => () => ({ status: 0, stdout: out });
  assert.equal(defaultVersion(git('v1.0.0\n'), null), '1.0.0');
  assert.equal(defaultVersion(git('v1.0.0-3-gabc1234\n'), null), '1.0.0-3-gabc1234');
  assert.equal(defaultVersion(() => ({ status: 128, stdout: '' }), null), 'dev');
  assert.equal(defaultVersion(git('v9\n'), '2.5.0'), '2.5.0', 'a version in package.json wins');
});

test('a tree with edits under shaders or LICENSE is dirty and the zip name says so', () => {
  assert.equal(isDirty(() => ({ status: 0, stdout: ' M shaders/settings.glsl\n' })), true);
  assert.equal(isDirty(() => ({ status: 0, stdout: '' })), false);
  assert.throws(() => isDirty(() => ({ status: 128, stdout: '', stderr: 'fatal: not a git repository' })), /not a git repository/);
  assert.equal(zipName('1.0.0', false), 'solane-1.0.0.zip');
  assert.equal(zipName('1.0.0', true), 'solane-1.0.0-dirty.zip');
});

import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const shaders = path.resolve(import.meta.dirname, '..', '..', 'shaders');
const read = rel => fs.readFileSync(path.join(shaders, rel), 'utf8');

// Rules of single fixes that no capture shows at once. Each one names the issue it keeps fixed.

test('#17 the wet lens offset depends on the fade, never on the absolute time', () => {
  const finalPass = read('program/final.glsl');
  assert.doesNotMatch(finalPass, /frameTimeCounter/, 'an absolute time times a fade strobes after a long session');
  assert.match(finalPass, /q\.y \+= WL_SLIDE \* \(1\.0 - wl\);/);
});

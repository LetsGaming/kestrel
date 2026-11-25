import test from 'node:test';
import assert from 'node:assert/strict';
import { normalise, lineDiff } from '../preprocess_identity.mjs';

test('normalise drops #line directives and blank lines', () => {
  assert.equal(normalise('#line 1 0\n\nfloat a;\n   \n#line 5 2\nfloat b;\n'), 'float a;\nfloat b;');
});

test('lineDiff lists lines only on one side', () => {
  const d = lineDiff('a\nb\nc', 'a\nc\nd');
  assert.deepEqual(d, ['- b', '+ d']);
});

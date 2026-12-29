import assert from 'node:assert/strict';
import { test } from 'node:test';
import { inShort } from '../js/core/duration.js';

test('a time is one number, and never more than it was', () => {
  for (const [milliseconds, words] of [[0, '1 s'], [9999, '9 s'], [119_999, '119 s'], [120_000, '2 min'], [7_199_999, '119 min'], [7_200_000, '2 hr'], [10_799_999, '2 hr']]) assert.equal(inShort(milliseconds), words);
});

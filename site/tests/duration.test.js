import assert from 'node:assert/strict';
import { test } from 'node:test';
import { inShort, inWords } from '../js/core/duration.js';

test('says a duration in words, one unit or two', () => {
  assert.equal(inWords(0), '1 second');
  assert.equal(inWords(9_400), '9 seconds');
  assert.equal(inWords(60_000), '1 minute');
  assert.equal(inWords(61_000), '1 minute 1 second');
  assert.equal(inWords(3_600_000), '1 hour');
  assert.equal(inWords(7_260_000), '2 hours 1 minute');
});

test('says the same in short', () => {
  assert.equal(inShort(200), '1 s');
  assert.equal(inShort(72_000), '1 min 12 s');
  assert.equal(inShort(120_000), '2 min');
  assert.equal(inShort(3_600_000), '1 hr');
  assert.equal(inShort(7_500_000), '2 hr 5 min');
});

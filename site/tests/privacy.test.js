import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { test } from 'node:test';

const read = (name) => readFileSync(new URL(`../${name}`, import.meta.url), 'utf8');
const page = read('privacy.html'), limits = read('../relay/src/limits.ts');

test('it says of the server what the server does', () => {
  const days = Number(/linkLives: (\d+) \* 86_400/.exec(limits)[1]);
  assert.ok(page.includes(`not used for ${days} days`));
  assert.ok(Number(/nameLives: (\d+) \* 60/.exec(limits)[1]) + 60 <= 75, 'the cleaning once an hour takes the first name');
});

test('it loads nothing of others, runs nothing, and is found from the page', () => {
  assert.ok(!/<script/.test(page));
  for (const [, address] of page.matchAll(/<(?:link|img)[^>]+(?:href|src)="([^"]+)"/g)) {
    assert.ok(address === 'https://notch.layerflow3d.com/privacy.html' || existsSync(new URL(`../${address}`, import.meta.url)), address);
  }
  assert.equal(read('index.html').split('href="privacy.html"').length, 3);
});

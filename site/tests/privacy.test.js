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

test('a name of a session is sent only if that is turned on, and is not kept: both pages say so, and it is so', () => {
  assert.match(page, /The name of the session, or else of the project, goes with it only if you turn that on/);
  assert.match(page, /the agent may have made it from what was said in it/);
  assert.match(page, /It does not keep the sentences, names of sessions or projects/);
  assert.match(read('index.html'), /The name of the session goes with it only if you turn that on: the agent may have made it from the conversation\. We do not keep it\./);
  assert.match(read('../Sources/App/PhoneChoices.swift'), /sendsSessions = defaults\.object\(forKey: Key\.sessions\) as\? Bool \?\? false/);
  assert.ok(!/chat TEXT|session|project/i.test(read('../relay/schema.sql')), 'the database has no place for a name of either');
});

test('it loads nothing of others, runs nothing, and is found from the page', () => {
  assert.ok(!/<script/.test(page));
  for (const [, address] of page.matchAll(/<(?:link|img)[^>]+(?:href|src)="([^"]+)"/g)) {
    assert.ok(address === 'https://notch.layerflow3d.com/privacy.html' || existsSync(new URL(`../${address}`, import.meta.url)), address);
  }
  assert.equal(read('index.html').split('href="privacy.html"').length, 3);
});

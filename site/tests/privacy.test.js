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

test('a name of a session and a question are sent only if that is turned on, and not kept: both pages say so, and it is so', () => {
  assert.match(page, /The name of the session, or else of the project, and the question that an agent asks you go with it only if you turn that on/);
  assert.match(page, /the agent may have made it from what was said in it/);
  assert.match(page, /It does not keep the sentences, questions, names of sessions or projects/);
  assert.match(read('index.html'), /The name of the session and the question it asks go with it only if you turn that on: both may tell what the conversation is about\. We keep neither\./);
  assert.match(read('../Sources/App/PhoneChoices.swift'), /sendsSessions = defaults\.object\(forKey: Key\.sessions\) as\? Bool \?\? false/);
  assert.match(read('../Sources/App/PhoneChoices.swift'), /sendsQuestions = defaults\.object\(forKey: Key\.questions\) as\? Bool \?\? false/);
  assert.match(page, /A question is sent in the words of the agent, 200 characters at most/);
  assert.match(read('../relay/src/plainWords.ts'), /askedQuestion = .*mostSigns: 200/);
  assert.ok(!/chat TEXT|question|session|project/i.test(read('../relay/schema.sql')), 'the database has no place for a name of either');
});

test('both pages name all that is told, by the kinds the server knows', () => {
  const said = { waits: 'an agent waits for you', failed: 'has stopped', test: 'you send a test', build: 'a build of yours has failed', review: 'you are asked for a review', start: 'envai has stopped the start of an agent' };
  const kinds = [...read('../relay/src/event.ts').matchAll(/Kinds = \[(.*?)\]/g)].flatMap(([, list]) => [...list.matchAll(/"(\w+)"/g)].map(([, kind]) => kind));
  assert.deepEqual([...kinds, 'start'].sort(), Object.keys(said).sort());
  for (const words of Object.values(said)) assert.ok(page.includes(words), words);
  assert.match(page, /plans, files and code are not sent, nor the title of a pull request, a branch, or what envai has found/);
  const index = read('index.html');
  assert.match(index, /which agent waits or has stopped, that a build has failed, a review is asked of you or envai has stopped a start, never what a pull request is called/);
  assert.match(index, /<dt>In Telegram, when you are away<\/dt><dd>An agent waits or has stopped, a build failed, a review is asked<\/dd>/);
});

test('it loads nothing of others, runs nothing, and is found from the page', () => {
  assert.ok(!/<script/.test(page));
  for (const [, address] of page.matchAll(/<(?:link|img)[^>]+(?:href|src)="([^"]+)"/g)) {
    assert.ok(address === 'https://notch.layerflow3d.com/privacy.html' || existsSync(new URL(`../${address}`, import.meta.url)), address);
  }
  assert.equal(read('index.html').split('href="privacy.html"').length, 3);
});

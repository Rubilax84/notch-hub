import assert from 'node:assert/strict';
import { test } from 'node:test';
import { initialWorld, isAtWork, isKeptAwake, reduceWorld } from '../js/hub/world.js';

const shop = { id: 'shop', name: 'Checkout tests', place: 'shop' };
const other = { id: 'other', name: 'New homepage', place: 'landing' };
const after = (...events) => events.reduce(reduceWorld, initialWorld);
const status = (world, id = 'shop') => world.sessions.find((s) => s.id === id)?.status;

test('a session that asks waits, and the edge lights up orange for as long as it lasts', () => {
  const world = after({ type: 'works', session: shop }, { type: 'asks', request: { id: 'r', session: shop } });
  assert.equal(status(world), 'waiting');
  assert.equal(world.request.session, 'shop');
  assert.equal(world.sessions.length, 1);
  assert.deepEqual(world.happening, { number: 1, tone: 'orange', lasts: true });
});

test('an answer lets the session work, and leaving it to the agent does not', () => {
  const asked = after({ type: 'works', session: other }, { type: 'asks', request: { id: 'r', session: shop } });
  for (const answer of ['allow', 'deny', 'choose', 'approve', 'keepPlanning']) {
    const world = reduceWorld(asked, { type: 'answers', answer });
    assert.equal(world.request, null);
    assert.equal(status(world), 'working');
    assert.equal(status(world, 'other'), 'working');
  }
  const left = reduceWorld(asked, { type: 'answers', answer: 'leave' });
  assert.equal(left.request, null);
  assert.equal(status(left), 'waiting');
});

test('an answer without a request changes nothing', () => {
  const world = after({ type: 'works', session: shop });
  assert.equal(reduceWorld(world, { type: 'answers', answer: 'allow' }), world);
});

test('what is done is news until the hub was open, and stays in the list until it is cleared', () => {
  const done = after({ type: 'works', session: shop }, { type: 'finishes', id: 'shop' });
  assert.equal(done.sessions[0].isNew, true);
  assert.deepEqual(done.happening, { number: 1, tone: 'green', lasts: false });
  const seen = reduceWorld(done, { type: 'wasSeen' });
  assert.equal(seen.sessions[0].isNew, false);
  assert.equal(status(seen), 'finished');
  assert.equal(reduceWorld(seen, { type: 'clears', id: 'shop' }).sessions.length, 0);
});

test('a session that is not there cannot finish', () => {
  assert.equal(reduceWorld(initialWorld, { type: 'finishes', id: 'shop' }), initialWorld);
});

test('a stopped session has its cause and a red light, and loses the cause when it works again', () => {
  const world = after({ type: 'stops', session: shop, cause: 'Too many requests' });
  assert.equal(world.sessions[0].cause, 'Too many requests');
  assert.deepEqual(world.happening, { number: 1, tone: 'red', lasts: true });
  assert.equal(reduceWorld(world, { type: 'works', session: shop }).sessions[0].cause, undefined);
});

test('each thing that happens is a light of its own', () => {
  const world = after({ type: 'buildFails' }, { type: 'reviewIsAsked' }, { type: 'limitIsNear' });
  assert.deepEqual(world.happening, { number: 3, tone: 'yellow', lasts: false });
});

test('a script and the choice to stay awake light nothing up', () => {
  const world = after({ type: 'shows', program: { title: 'Backup', progress: 0.4 } }, { type: 'keepsAwake', choice: 'always' });
  assert.equal(world.happening, null);
  assert.equal(reduceWorld(world, { type: 'hides' }).program, null);
  assert.equal(reduceWorld(initialWorld, { type: 'hides' }), initialWorld);
  assert.equal(reduceWorld(initialWorld, { type: 'keepsAwake', choice: 'off' }), initialWorld);
});

test('a build that was put away comes back when it fails again', () => {
  const away = after({ type: 'buildFails' }, { type: 'putsBuildAway' });
  assert.equal(away.build.isPutAway, true);
  assert.equal(reduceWorld(away, { type: 'buildFails' }).build.isPutAway, false);
});

test('the Mac is kept awake always, or only while an agent works', () => {
  const works = { type: 'works', session: shop };
  assert.equal(isKeptAwake(initialWorld), false);
  assert.equal(isKeptAwake(after({ type: 'keepsAwake', choice: 'always' })), true);
  assert.equal(isKeptAwake(after({ type: 'keepsAwake', choice: 'agents' })), false);
  assert.equal(isKeptAwake(after({ type: 'keepsAwake', choice: 'agents' }, works)), true);
  const waits = after({ type: 'keepsAwake', choice: 'agents' }, { type: 'asks', request: { id: 'r', session: shop } });
  assert.equal(isAtWork(waits), false);
  assert.equal(isKeptAwake(waits), false);
});

test('reading on settles all that was open', () => {
  const world = after(
    { type: 'asks', request: { id: 'r', session: shop } }, { type: 'stops', session: other }, { type: 'buildFails' }, { type: 'reviewIsAsked' },
    { type: 'limitIsNear' }, { type: 'shows', program: { title: 'Backup', progress: 0 } }, { type: 'settles' },
  );
  assert.equal(world.request, null);
  assert.equal(world.program, null);
  assert.equal(world.build.isPutAway, true);
  assert.equal(world.hasNewReview || world.hasNewLimit, false);
  assert.equal(status(world), 'working');
  assert.equal(status(world, 'other'), 'stopped');
  assert.ok(world.sessions.every((s) => !s.isNew));
});

test('an event nobody knows changes nothing', () => {
  assert.equal(reduceWorld(initialWorld, { type: 'sings' }), initialWorld);
});

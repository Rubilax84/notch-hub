import assert from 'node:assert/strict';
import { test } from 'node:test';
import { glance, spoken } from '../js/hub/glance.js';
import { initialWorld, reduceWorld } from '../js/hub/world.js';

const shop = { id: 'shop', name: 'Checkout tests' }, other = { id: 'other', name: 'New homepage' };
const after = (...events) => events.reduce(reduceWorld, initialWorld);

const works = { type: 'works', session: other };
const program = { type: 'shows', program: { title: 'Backup', progress: 0.4 } };
const review = { type: 'reviewIsAsked' };
const done = [{ type: 'works', session: { id: 'd', name: 'Search' } }, { type: 'finishes', id: 'd' }];
const limit = { type: 'limitIsNear' };
const stopped = { type: 'stops', session: { id: 's', name: 'Slow query' } };
const build = { type: 'buildFails' };
const asks = { type: 'asks', request: { id: 'r', session: shop } };

test('an ordinary notch says nothing', () => {
  assert.equal(glance(initialWorld), null);
  assert.equal(spoken(null), 'Notch Hub. Nothing is going on.');
});

test('the most urgent thing is named', () => {
  const inOrder = [[works, 'sparkles'], [program, 'hammer'], [review, 'eye'], [done, 'check'], [limit, 'gauge'], [stopped, 'exclamation'], [build, 'tools'], [asks, 'hand']];
  const sofar = [];
  for (const [events, symbol] of inOrder) {
    sofar.push(...[events].flat());
    assert.equal(glance(after(...sofar)).symbol, symbol);
  }
});

test('work has a number and no words', () => {
  const telling = glance(after(works, { type: 'works', session: shop }));
  assert.equal(telling.count, 2);
  assert.equal(telling.title, undefined);
  assert.equal(spoken(telling), '2 working.');
});

test('words go once they were told, but not while somebody waits or something goes on', () => {
  const told = (...events) => { const world = after(...events); return glance(reduceWorld(world, { type: 'wasTold', what: glance(world).what })); };
  assert.equal(told(build).title, undefined);
  assert.equal(told(build).lasting, 'red');
  assert.equal(told(...done).title, undefined);
  assert.equal(told(asks).title, 'Checkout tests');
  assert.equal(told(program).title, 'Backup');
});

test('only what waits or has failed glows on', () => {
  assert.equal(glance(after(asks)).lasting, 'orange');
  assert.equal(glance(after(stopped)).lasting, 'red');
  assert.equal(glance(after(build)).lasting, 'red');
  for (const events of [[limit], done, [review], [program], [works]]) assert.equal(glance(after(...events)).lasting, undefined);
});

test('a click leads to the very thing', () => {
  assert.equal(glance(after(asks)).page, 'attention');
  assert.equal(glance(after(asks, { type: 'answers', answer: 'leave' })).page, 'overview');
  assert.equal(glance(after(stopped)).page, 'sessions');
  assert.equal(glance(after(build)).page, 'code');
  assert.equal(glance(after(limit)).page, 'limits');
});

test('the one that asks is named before another that waits', () => {
  const world = after({ type: 'asks', request: { id: 'a', session: other } }, { type: 'answers', answer: 'leave' }, asks);
  assert.equal(glance(world).title, 'Checkout tests');
  assert.equal(glance(world).count, 2);
  assert.equal(spoken(glance(world)), 'Checkout tests, Waiting.');
});

test('what was put away or seen is not named', () => {
  assert.equal(glance(after(build, { type: 'putsBuildAway' })), null);
  assert.equal(glance(after(stopped, { type: 'wasSeen' })), null);
  assert.equal(glance(after(...done, { type: 'wasSeen' })), null);
});

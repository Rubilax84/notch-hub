import assert from 'node:assert/strict';
import { test } from 'node:test';
import { initialHub, reduceHub } from '../js/hub/hub.js';
import { glance } from '../js/hub/glance.js';

const shop = { id: 'shop', name: 'Checkout tests' };
const after = (...events) => events.reduce(reduceHub, initialHub);
const stopped = { type: 'stops', session: shop };

test('a look at the hub takes the news away', () => {
  const hub = after(stopped, { type: 'pressed' });
  assert.equal(hub.surface.page, 'sessions');
  assert.equal(glance(hub.world), null);
});

test('a look at a card does not', () => {
  const hub = after(stopped, { type: 'asks', request: { id: 'r', session: { id: 'o', name: 'Other' } }, isShown: 'byItself' });
  assert.equal(hub.surface.page, 'attention');
  assert.equal(hub.world.sessions.find((s) => s.id === 'shop').isNew, true);
});

test('the card that came by itself goes with its answer', () => {
  const hub = after({ type: 'asks', request: { id: 'r', session: shop }, isShown: 'byItself' }, { type: 'answers', answer: 'allow' });
  assert.equal(hub.surface.page, null);
  assert.equal(hub.world.sessions[0].status, 'working');
});

test('a card folded up can be opened again as long as it is not answered', () => {
  const hub = after({ type: 'asks', request: { id: 'r', session: shop }, isShown: 'byItself' }, { type: 'readOn' });
  assert.equal(hub.surface.page, null);
  assert.equal(glance(hub.world).lasting, 'orange');
  assert.equal(reduceHub(hub, { type: 'pressed' }).surface.page, 'attention');
});

test('nothing changes for an event nobody knows', () => {
  assert.equal(reduceHub(initialHub, { type: 'sings' }), initialHub);
});

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createStore } from '../js/core/store.js';

test('tells listeners of a change, and not of an event that changed nothing', () => {
  const store = createStore((n, { by }) => n + by, 1), heard = [];
  const stop = store.subscribe((now, before) => heard.push([before, now]));
  store.send({ by: 2 });
  store.send({ by: 0 });
  stop();
  store.send({ by: 5 });
  assert.deepEqual(heard, [[1, 3]]);
  assert.equal(store.state, 8);
});

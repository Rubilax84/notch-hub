import assert from 'node:assert/strict';
import { test } from 'node:test';
import { freshness, keepFresh, loadedTime, timeOnSite } from '../js/page/fresh.js';

function watched(loadedAt, answers) {
  let reloads = 0;
  const check = freshness({ loadedAt, served: async () => answers.shift(), reload: () => reloads++ });
  return { check, get reloads() { return reloads; } };
}

test('a page just fetched takes the first answer as its own and reloads only for a newer one, once', async () => {
  const it = watched(null, [100, 100, 200, 200]);
  await it.check(); await it.check();
  assert.equal(it.reloads, 0);
  await it.check();
  assert.equal(it.reloads, 1);
  await it.check();
  assert.equal(it.reloads, 1);
});

test('a page out of the memory of the browser is compared at once', async () => {
  const old = watched(100, [200]), same = watched(200, [200]), older = watched(300, [200]);
  await old.check(); await same.check(); await older.check();
  assert.deepEqual([old.reloads, same.reloads, older.reloads], [1, 0, 0]);
});

test('no answer changes nothing, and the next one still counts', async () => {
  const it = watched(100, [null, 200]);
  await it.check();
  assert.equal(it.reloads, 0);
  await it.check();
  assert.equal(it.reloads, 1);
});

test('the time on the site is asked past the cache and without the page itself', async () => {
  const asked = [], give = (ok, time) => async (...how) => { asked.push(how); return { ok, headers: new Map([['last-modified', time]]) }; };
  assert.equal(await timeOnSite('/', give(true, 'Wed, 30 Dec 2026 10:48:49 GMT')), Date.UTC(2026, 11, 30, 10, 48, 49));
  assert.deepEqual(asked, [['/', { method: 'HEAD', cache: 'no-store' }]]);
  assert.equal(await timeOnSite('/', give(false, 'Wed, 30 Dec 2026 10:48:49 GMT')), null);
  assert.equal(await timeOnSite('/', give(true, undefined)), null);
  assert.equal(await timeOnSite('/', async () => { throw new TypeError('no net'); }), null);
});

test('only a page brought back can be old when it opens', () => {
  assert.equal(loadedTime('back_forward', '12/30/2026 10:48:49'), new Date(2026, 11, 30, 10, 48, 49).getTime());
  for (const way of ['navigate', 'reload', undefined]) assert.equal(loadedTime(way, '12/30/2026 10:48:49'), null);
  assert.equal(loadedTime('back_forward', ''), null);
});

test('it asks when it opens and when somebody comes back, not when they leave', async (t) => {
  const page = Object.assign(new EventTarget(), { visibilityState: 'visible', lastModified: '' });
  const frame = Object.assign(new EventTarget(), { performance: { getEntriesByType: () => [] }, location: { pathname: '/', reload() {} } });
  let asked = 0;
  t.mock.method(globalThis, 'fetch', async () => { asked++; return { ok: false }; });
  const tell = (target, name, more = {}) => target.dispatchEvent(Object.assign(new Event(name), more));
  keepFresh(page, frame);
  assert.equal(asked, 1);
  tell(page, 'visibilitychange'); assert.equal(asked, 2);
  page.visibilityState = 'hidden'; tell(page, 'visibilitychange'); assert.equal(asked, 2);
  tell(frame, 'pageshow', { persisted: false }); assert.equal(asked, 2);
  tell(frame, 'pageshow', { persisted: true }); assert.equal(asked, 3);
  tell(frame, 'focus'); assert.equal(asked, 4);
});

import assert from 'node:assert/strict';
import { afterEach, test } from 'node:test';
import { letEnter } from '../js/page/arrival.js';

const SCREEN = 800;
let observers;

/** The page with groups at these places, and what the browser would tell of them. */
function page(...tops) {
  observers = [];
  globalThis.innerHeight = SCREEN;
  globalThis.IntersectionObserver = class {
    constructor(tell) { this.tell = tell; this.seen = new Set(); observers.push(this); }
    observe(target) { this.seen.add(target); }
    unobserve(target) { this.seen.delete(target); }
  };
  const groups = tops.map((top) => { const classes = new Set(); return { top, classes, classList: { add: (name) => classes.add(name) } }; });
  letEnter({ querySelectorAll: () => groups });
  const [come, near] = observers;
  const tell = (observer, target, isIntersecting = true) => { if (observer.seen.has(target)) observer.tell([{ target, isIntersecting, boundingClientRect: { top: target.top } }]); };
  return { groups, come: (g, is) => tell(come, g, is), near: (g, is) => tell(near, g, is) };
}

afterEach(() => { delete globalThis.IntersectionObserver; delete globalThis.innerHeight; });

test('words are put off just before they come up, and enter once they are on the screen', () => {
  const { groups: [group], near, come } = page(SCREEN + 100);
  near(group, false);
  assert.deepEqual([...group.classes], [], 'far away nothing is touched');
  near(group);
  assert.deepEqual([...group.classes], ['enters']);
  come(group, false);
  assert.deepEqual([...group.classes], ['enters']);
  come(group);
  assert.deepEqual([...group.classes], ['enters', 'is-in']);
  assert.ok(observers.every((observer) => observer.seen.size === 0), 'it happens once');
});

test('what is on the screen already is never taken away again', () => {
  const { groups: [group], near, come } = page(SCREEN - 1);
  near(group);
  come(group);
  assert.deepEqual([...group.classes], []);
});

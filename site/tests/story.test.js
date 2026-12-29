import assert from 'node:assert/strict';
import { test } from 'node:test';
import { initialHub, reduceHub } from '../js/hub/hub.js';
import { createStore } from '../js/core/store.js';
import { glance } from '../js/hub/glance.js';
import { afterAnswer } from '../js/story/after-answer.js';
import { firstRequest, TIMES } from '../js/story/first-request.js';
import { scenes } from '../js/story/scenes.js';
import { fakeClock } from './fakes.js';

function stage(reader = {}) {
  const clock = fakeClock(1000), store = createStore(reduceHub, initialHub), send = store.send;
  const first = firstRequest({ clock, send, ...reader }), next = afterAnswer({ clock, send });
  const page = scenes({ send, isFirstRequestOver: () => first.measured.askedAt !== null });
  const answer = (kind) => {
    const session = store.state.world.request.session;
    first.wasAnswered(kind);
    send({ type: 'answers', answer: kind });
    next.wasAnswered(session, kind);
  };
  return { clock, store, send, first, page, answer, next, telling: () => glance(store.state.world) };
}

test('the agent works, asks once by itself, and is done after a yes', () => {
  const s = stage();
  s.first.begin();
  assert.equal(s.telling().symbol, 'sparkles');
  s.clock.pass(TIMES.beforeAsking - 1);
  assert.equal(s.store.state.surface.page, null);
  s.clock.pass(1);
  assert.equal(s.store.state.surface.page, 'attention');
  s.clock.pass(6000);
  s.answer('allow');
  assert.equal(s.store.state.surface.page, null);
  assert.equal(s.telling().symbol, 'sparkles');
  assert.equal(s.first.measured.answeredAt - s.first.measured.askedAt, 6000);
  s.clock.pass(TIMES.afterAnswer);
  assert.equal(s.telling().state, 'Done');
  assert.ok(s.clock.isIdle);
});

test('whoever reads fast is asked at once, and only once', () => {
  const s = stage();
  s.first.begin();
  s.first.hurry();
  assert.equal(s.first.measured.askedAt, 1000);
  s.first.hurry();
  s.clock.pass(TIMES.beforeAsking * 2);
  assert.equal(s.store.state.world.happening.number, 1);
});

test('nothing opens over what is being read: a hurried request is told by the closed notch', () => {
  const s = stage();
  s.first.begin();
  s.first.hurry();
  assert.equal(s.store.state.surface.page, null);
  assert.equal(s.telling().state, 'Waiting');
  assert.equal(s.first.measured.cameByItself, false);
});

test('whoever is on the move is asked once at rest, with an open card only at the top', () => {
  for (const isAtTop of [true, false]) {
    let isResting = false;
    const s = stage({ isAtRest: () => isResting, isAtTop: () => isAtTop });
    s.first.begin();
    s.clock.pass(TIMES.beforeAsking + 3 * TIMES.untilNextLook);
    assert.equal(s.first.measured.askedAt, null);
    isResting = true;
    s.clock.pass(TIMES.untilNextLook);
    assert.equal(s.store.state.surface.page, isAtTop ? 'attention' : null);
    assert.equal(s.first.measured.cameByItself, isAtTop);
    assert.ok(s.clock.isIdle);
  }
});

test('a hurried request calls off the one that waits for rest', () => {
  const s = stage({ isAtRest: () => false });
  s.first.begin();
  s.clock.pass(TIMES.beforeAsking);
  s.first.hurry();
  assert.ok(s.clock.isIdle);
  assert.equal(s.store.state.world.happening.number, 1);
});

test('a request that is given back goes on waiting and has no time', () => {
  const s = stage();
  s.first.begin();
  s.first.hurry();
  s.answer('leave');
  assert.equal(s.first.measured.answeredAt, null);
  s.clock.pass(60_000);
  assert.equal(s.telling().state, 'Waiting');
});

test('only the first answer is measured, and none before it was asked', () => {
  const s = stage();
  s.first.wasAnswered('allow');
  assert.equal(s.first.measured.answeredAt, null);
  s.first.hurry();
  s.clock.pass(3000);
  s.first.wasAnswered('deny');
  s.clock.pass(3000);
  s.first.wasAnswered('allow');
  assert.deepEqual(s.first.measured, { askedAt: 1000, answeredAt: 4000, answer: 'deny', leftAt: null, cameByItself: false });
});

test('planning on is no end, and asked again it is not done either', () => {
  const s = stage();
  s.first.hurry();
  s.page.wishes('plan');
  s.answer('keepPlanning');
  assert.ok(s.clock.isIdle);
  s.page.wishes('plan');
  s.answer('approve');
  s.next.askedAgain('checkout');
  assert.ok(s.clock.isIdle);
  s.next.wasAnswered('checkout', 'approve');
  s.next.wasAnswered('checkout', 'leave');
  assert.ok(s.clock.isIdle);
});

test('a section tells its thing once, closed, and settles what was open', () => {
  const s = stage();
  s.first.hurry();
  s.page.arrives('code');
  assert.equal(s.store.state.surface.page, null);
  assert.equal(s.telling().symbol, 'tools');
  s.page.arrives('answers');
  assert.equal(s.telling().title, 'New homepage');
  s.send({ type: 'settles' });
  s.page.arrives('code');
  assert.notEqual(s.telling()?.symbol, 'tools');
});

test('nothing is told before the first request, or by a section without a thing', () => {
  const s = stage();
  s.page.arrives('mac');
  assert.equal(s.telling(), null);
  s.first.hurry();
  s.page.arrives('questions');
  assert.equal(s.telling().state, 'Waiting');
});

test('a button does what it says, as often as it is pressed', () => {
  const s = stage();
  const page = () => s.store.state.surface.page;
  for (const name of ['permission', 'question', 'plan', 'server']) { s.page.wishes(name); assert.equal(page(), 'attention'); assert.equal(s.store.state.world.request.id, name); }
  s.send({ type: 'escaped' });
  for (const [name, state] of [['waits', 'Waiting'], ['stops', 'Stopped'], ['finishes', 'Done'], ['review', 'Review']]) { s.page.wishes(name); assert.equal(page(), null); assert.equal(s.telling().state, state); }
  for (const name of ['mac', 'limits', 'code']) { s.page.wishes(name); assert.equal(page(), name); }
  s.page.wishes('hub');
  assert.equal(page(), 'overview');
  const before = s.store.state;
  s.page.wishes('nonsense');
  assert.equal(s.store.state, before);
});

test('each light is shown whenever its word lies under the notch, and puts out the one before', () => {
  const s = stage();
  s.page.arrives('stops');
  assert.equal(s.store.state.world.happening, null); // not before the first request
  s.first.hurry();
  const shown = [['waits', 'orange'], ['stops', 'red'], ['finishes', 'green'], ['review', 'lilac'], ['stops', 'red']];
  for (const [i, [section, tone]] of shown.entries()) {
    s.page.arrives(section);
    s.page.arrives(section);
    assert.equal(s.store.state.world.happening.tone, tone);
    assert.equal(s.store.state.world.happening.number, i + 2);
    assert.equal(s.store.state.surface.page, null);
  }
});

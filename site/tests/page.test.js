import assert from 'node:assert/strict';
import { test } from 'node:test';
import { cardTime, leftInWords } from '../js/story/card-time.js';
import { fakeClock } from './fakes.js';
import { newest } from '../js/page/release.js';
import { restOfReader } from '../js/page/rest.js';
import { twiceInWords } from '../js/page/twice.js';

const HOME = 'https://notch.layerflow3d.com/mac/notchHubMac_';

test('time is told in minutes, and in seconds only in the last one', () => {
  assert.equal(leftInWords(600_000), '10 min');
  assert.equal(leftInWords(540_001), '10 min');
  assert.equal(leftInWords(540_000), '9 min');
  assert.equal(leftInWords(60_001), '2 min');
  assert.equal(leftInWords(60_000), '60 s');
  assert.equal(leftInWords(1), '1 s');
});

function watched() {
  const clock = fakeClock(), told = [];
  let over = 0;
  return { clock, told, time: cardTime({ clock, tell: (words) => told.push(words), isOver: () => over++ }), get over() { return over; } };
}

test('a permission counts its seconds and is over after a minute, once', () => {
  const it = watched();
  it.time.start('permission', 1);
  it.clock.pass(2000);
  assert.deepEqual(it.told, ['60 s', '59 s', '58 s']);
  it.clock.pass(57_999);
  assert.equal(it.over, 0);
  it.clock.pass(1);
  assert.equal(it.over, 1);
  assert.ok(it.clock.isIdle);
});

test('a question is told once a minute until its last one', () => {
  const it = watched();
  it.time.start('question', 1);
  it.clock.pass(9 * 60_000);
  assert.deepEqual(it.told, ['10 min', '9 min', '8 min', '7 min', '6 min', '5 min', '4 min', '3 min', '2 min', '60 s']);
});

test('a folded card has no timer and goes on with what it had left', () => {
  const it = watched();
  it.time.start('permission', 1);
  it.clock.pass(10_500);
  it.time.stop();
  assert.ok(it.clock.isIdle);
  it.clock.pass(100_000);
  it.time.start('permission', 1);
  assert.equal(it.told.at(-1), '50 s');
  it.clock.pass(49_499);
  assert.equal(it.over, 0);
  it.clock.pass(1);
  assert.equal(it.over, 1);
});

test('stopping twice takes no time off, and another card has its whole time', () => {
  const it = watched();
  it.time.stop();
  it.time.start('permission', 1);
  it.clock.pass(1000);
  it.time.stop();
  it.clock.pass(5000);
  it.time.stop();
  it.time.start('permission', 1);
  assert.equal(it.told.at(-1), '59 s');
  it.time.start('permission', 2);
  assert.equal(it.told.at(-1), '60 s');
});

test('the newest version is taken, by number and not by text', () => {
  assert.deepEqual(newest([{ version: '0.9.0', url: `${HOME}0.9.0.dmg` }, { version: '0.10.0', url: `${HOME}0.10.0.dmg` }, { version: '0.10', url: `${HOME}0.10.dmg` }]).version, '0.10.0');
  assert.equal(newest([{ version: '1.0', url: `${HOME}1.0.dmg` }, { version: '1.0.1', url: `${HOME}1.0.1.dmg` }]).version, '1.0.1');
});

test('a link that is not our own image is never taken', () => {
  for (const [version, url] of [['1.0.0', 'https://elsewhere.example/mac/notchHubMac_1.0.0.dmg'], ['1.0.0', 'http://notch.layerflow3d.com/mac/notchHubMac_1.0.0.dmg'], ['1.0.0', `${HOME}2.0.0.dmg`], ['1.0.0', undefined], [undefined, `${HOME}undefined.dmg`], ['1.0.0/../x', `${HOME}1.0.0/../x.dmg`]])
    assert.equal(newest([{ version, url }]), null, `${version} ${url}`);
  assert.equal(newest([]), null);
});

test('both waits are told from what was measured', () => {
  const open = twiceInWords({ askedAt: 0, answeredAt: null, answer: null }, 95_000, false);
  assert.equal(open.notchTook, open.terminalTook);
  assert.match(open.notch, /still answer/);
  assert.match(open.terminal, /nobody has told you/);
  const allowed = twiceInWords({ askedAt: 0, answeredAt: 4000, answer: 'allow' }, 95_000, true);
  assert.equal(allowed.notchTook, '4 s');
  assert.notEqual(allowed.terminalTook, '4 s');
  assert.match(allowed.notch, /you said yes/);
  assert.match(allowed.terminal, /to find it/);
  const left = twiceInWords({ askedAt: 0, answeredAt: null, answer: null, leftAt: 60_000 }, 95_000, false);
  assert.equal(left.notchTook, '60 s');
  assert.match(left.notch, /Nothing was decided/);
  assert.match(twiceInWords({ askedAt: 0, answeredAt: 90_000, answer: 'allow', leftAt: 60_000 }, 95_000, false).notch, /you said yes/);
  assert.match(twiceInWords({ askedAt: 0, answeredAt: 4000, answer: 'deny' }, 5000, false).notch, /you said no/);
});

test('a reader is at rest some time after the last movement, and never with a finger on the page', () => {
  const clock = fakeClock(1000), page = new EventTarget(), isAtRest = restOfReader(clock, page), tell = (type) => page.dispatchEvent(new Event(type));
  assert.equal(isAtRest(), true);
  tell('scroll');
  assert.equal(isAtRest(), false);
  clock.pass(899);
  assert.equal(isAtRest(), false);
  clock.pass(1);
  assert.equal(isAtRest(), true);
  tell('touchstart');
  clock.pass(5000);
  assert.equal(isAtRest(), false);
  for (const end of ['touchend', 'touchcancel']) {
    tell('touchstart');
    tell(end);
    assert.equal(isAtRest(), false);
    clock.pass(900);
    assert.equal(isAtRest(), true);
  }
});

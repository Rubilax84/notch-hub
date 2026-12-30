import assert from 'node:assert/strict';
import { test } from 'node:test';
import { CALM, LENGTH, life, power, shift } from '../js/view/breath.js';
import { closedForm, formOf } from '../js/view/shape.js';
import { spring } from '../js/view/spring.js';
import { awakeWords } from '../js/view/awake.js';

const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} is not ${b}`);

test('a breath rises twice and goes out, or stays as a calm glow', () => {
  near(power(0, false), 0);
  near(power(1.25, false), 1);
  near(power(2.2, false), 0.5);
  near(power(3.15, false), 1);
  near(power(LENGTH, false), 0);
  near(power(LENGTH, true), CALM);
  near(life(LENGTH, true), 0);
  near(life(LENGTH, false), 1);
});

test('the shades stay close to the colour of the state', () => {
  for (let time = 0; time < LENGTH; time += 0.1) for (let place = 0; place <= 1; place += 0.05) assert.ok(Math.abs(shift(place, time)) <= 360 * 0.055);
});

test('the closed notch is as large as what it tells', () => {
  assert.deepEqual(closedForm(null), { width: 185, height: 32, flare: 0, radius: 9 });
  assert.equal(closedForm({}).width, 241);
  assert.equal(closedForm({}).height, 32);
  assert.equal(closedForm({ lasting: 'orange' }).height, 36);
  assert.equal(closedForm({ title: 'Checkout tests', lasting: 'orange' }).height, 52);
  assert.equal(closedForm({ title: 'Backup', progress: 0 }).height, 59);
});

test('a spring begins and ends in its place, and only a bouncing one goes over it', () => {
  const points = ({ easing }) => easing.slice(7, -1).split(', ').map(Number);
  const calm = points(spring({ seconds: 0.36, bounce: 0 })), lively = points(spring({ seconds: 0.46, bounce: 0.2 }));
  for (const list of [calm, lively]) { assert.equal(list[0], 0); assert.equal(list.at(-1), 1); }
  assert.ok(Math.max(...calm) <= 1);
  assert.ok(Math.max(...lively) > 1);
});

test('the switch says what came of the choice', async () => {
  const { initialWorld, reduceWorld } = await import('../js/hub/world.js');
  const idle = { ...initialWorld, sessions: [] }, busy = reduceWorld(idle, { type: 'works', session: { id: 'a', name: 'A', place: 'shop', agent: 'Claude' } });
  assert.equal(awakeWords({ ...idle, awake: 'off' }), '');
  assert.equal(awakeWords({ ...idle, awake: 'always' }), 'Awake now');
  assert.equal(awakeWords({ ...idle, awake: 'agents' }), 'No agent is at work');
  assert.equal(awakeWords({ ...busy, awake: 'agents' }), 'Awake now');
});

test('the size that is seen is read back from the cut, in the middle of a move too', () => {
  const body = { width: 460, height: 60 };
  assert.deepEqual(formOf('inset(0px 137.5px 28px round 0px 0px 9px 9px)', body), { width: 185, height: 32, radius: 9 });
  assert.deepEqual(formOf('inset(0px 109.5px 8px 109.5px round 0px 0px 12.5px 12.5px)', body), { width: 241, height: 52, radius: 12.5 });
  assert.deepEqual(formOf('inset(-40px 109.5px 8px round 0px 0px 9px 9px)', body), { width: 241, height: 52, radius: 9 }, 'what is above the edge does not count');
  assert.deepEqual(formOf('inset(0px round 16px)', body), { width: 460, height: 60, radius: 16 });
  assert.equal(formOf('inset(0px 10px -4px round 0px 0px -1px -1px)', body).height, 64);
});

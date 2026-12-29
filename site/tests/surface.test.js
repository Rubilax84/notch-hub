import assert from 'node:assert/strict';
import { test } from 'node:test';
import { closed, reduceSurface } from '../js/hub/surface.js';

const none = { hasRequest: false, leadsTo: undefined }, asked = { hasRequest: true, leadsTo: 'attention' };
const step = (surface, type, context = none, more = {}) => reduceSurface(surface, { type, ...more }, context);
const hovered = { page: 'overview', isPinned: false, cameByItself: false }, pinned = { ...hovered, isPinned: true };
const own = { page: 'attention', isPinned: false, cameByItself: true };

test('the pointer opens the hub and closes it as it goes', () => {
  assert.deepEqual(step(closed, 'pointerRested'), hovered);
  assert.equal(step(hovered, 'pointerLeft'), closed);
  assert.equal(step(closed, 'pointerRested', asked).page, 'attention');
  assert.equal(step(hovered, 'pointerRested'), hovered);
  assert.equal(step(closed, 'pointerLeft'), closed);
});

test('a press keeps it open, and leads to what the words are about', () => {
  assert.deepEqual(step(closed, 'pressed'), pinned);
  assert.equal(step(closed, 'pressed', { hasRequest: false, leadsTo: 'limits' }).page, 'limits');
  assert.deepEqual(step(hovered, 'pressed'), pinned);
  assert.equal(step(pinned, 'pointerLeft'), pinned);
});

test('a card comes by itself, as wished, or not at all', () => {
  assert.deepEqual(step(closed, 'asks', asked, { isShown: 'byItself' }), own);
  assert.deepEqual(step(closed, 'asks', asked, { isShown: 'asWished' }), { page: 'attention', isPinned: true, cameByItself: false });
  assert.equal(step(closed, 'asks', asked), closed);
  assert.equal(step(own, 'pointerLeft', asked), own);
});

test('a page is opened by its name, a card only when there is one', () => {
  assert.equal(step(closed, 'opens', none, { page: 'mac' }).page, 'mac');
  assert.equal(step(closed, 'opens', none, { page: 'attention' }), closed);
  assert.equal(step(closed, 'opens', asked, { page: 'attention' }).page, 'attention');
  assert.equal(step(closed, 'opens', none, { page: 'nonsense' }), closed);
});

test('Escape leads from a page to the overview, and from there out', () => {
  const page = { ...pinned, page: 'mac' };
  assert.deepEqual(step(page, 'escaped'), pinned);
  assert.equal(step(pinned, 'escaped'), closed);
  assert.equal(step(own, 'escaped', asked), closed);
  assert.equal(step(closed, 'escaped'), closed);
});

test('the chevron leads back from a page only', () => {
  assert.equal(step({ ...pinned, page: 'mac' }, 'goesBack').page, 'overview');
  assert.equal(step(pinned, 'goesBack'), pinned);
  assert.equal(step(own, 'goesBack', asked), own);
});

test('an answered card goes, a page does not', () => {
  assert.equal(step(own, 'answers'), closed);
  assert.equal(step(own, 'settles'), closed);
  assert.equal(step(pinned, 'settles'), pinned);
});

test('reading on, or a press elsewhere, folds it up', () => {
  for (const type of ['readOn', 'pressedElsewhere']) {
    assert.equal(step(own, type, asked), closed);
    assert.equal(step(pinned, type), closed);
    assert.equal(step(closed, type), closed);
  }
});

test('an event nobody knows changes nothing', () => assert.equal(step(pinned, 'sings'), pinned));

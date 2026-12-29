import { icon, make } from './dom.js';
import { isAtWork, isKeptAwake } from '../hub/world.js';

const CHOICES = [['off', 'Off'], ['agents', 'While Agents Work'], ['always', 'Always']];

/** The switch "Keep Mac Awake", as the page of Mac has it. The section about it on this page has the same, so both go together. */
export function awakeTile(name, choose) {
  const state = make('span', { class: 'quiet', role: 'status' });
  const inputs = CHOICES.map(([value, title]) => {
    const input = make('input', { type: 'radio', name, value, onchange: () => choose(value) });
    return { value, input, label: make('label', {}, input, make('span', {}, title)) };
  });
  const element = make('fieldset', { class: 'tile tint-mac awake-tile' },
    make('legend', { class: 'sr-only' }, 'Keep Mac Awake'),
    make('div', { class: 'row' }, make('span', { class: 'tile-head tone-cyan', 'aria-hidden': 'true' }, icon('cup'), 'Keep Mac Awake'), make('span', { class: 'gap' }), state),
    make('div', { class: 'segments' }, inputs.map(({ label }) => label)),
    make('span', { class: 'quiet' }, 'Closing the lid still puts it to sleep.'));
  return {
    element,
    update(world) {
      for (const { value, input } of inputs) input.checked = value === world.awake;
      const words = awakeWords(world);
      if (state.textContent !== words) state.textContent = words;
    },
  };
}

/** What came of the choice. */
export function awakeWords(world) {
  if (isKeptAwake(world)) return 'Awake now';
  return world.awake === 'agents' && !isAtWork(world) ? 'No agent is at work' : '';
}

import { badge, button } from './parts.js';
import { make } from './dom.js';

/**
 * The cards on which an agent is answered. Each is made of a request and `answer`, a function that is told what was pressed,
 * and gives its element and `tellTime` for what is left.
 */
export const TITLES = { permission: 'Permission', question: 'Question', plan: 'Plan' };

const ASKS = { permission: 'asks to use Bash', question: 'has a question for you', plan: 'has a plan for you to approve' };

export function card(request, session, answer) {
  const time = make('span', { class: 'time-left' });
  const row = (...answers) => make('div', { class: 'answer-row' }, button(`Leave to ${session.agent}`, () => answer('leave')), time, make('span', { class: 'gap' }), answers);
  const element = make('div', { class: 'ask-card', role: 'group', 'aria-label': `${session.agent} ${ASKS[request.kind]}`, tabindex: '-1' }, title(request, session), bodies[request.kind](request, answer, row));
  return { element, tellTime: (words) => { time.textContent = words; } };
}

function title(request, session) {
  return make('div', { class: 'tile tint-waiting ask-title' }, badge('hand', 'waiting', 34),
    make('div', {},
      make('strong', {}, `${session.agent}${request.on ? ` on ${request.on}` : ''} ${ASKS[request.kind]}`),
      make('code', {}, request.folder), make('span', { class: 'quiet' }, session.name)));
}

const bodies = {
  permission: (request, answer, row) => [
    make('div', { class: 'sheet' }, request.parts.map(([name, text]) => make('div', { class: 'part' }, make('code', { class: 'quiet' }, name), make('code', {}, text)))),
    row(button('Deny', () => answer('deny')), button('Allow', () => answer('allow'))),
  ],

  question: (request, answer, row) => [
    make('div', { class: 'question' }, make('span', { class: 'quiet' }, request.topic), make('strong', {}, request.text), make('span', { class: 'quiet' }, 'Click an option to send it.')),
    make('div', { class: 'options' }, request.options.map(({ label, detail, tone }) => make('button', { type: 'button', class: `option option-${tone ?? 'plain'}`, onclick: () => answer('choose') },
      make('b', {}, label), make('span', { class: 'quiet' }, detail)))),
    row(),
  ],

  plan: (request, answer, row) => [
    make('div', { class: 'sheet plan' }, make('strong', {}, request.title), make('ol', {}, request.steps.map((step) => make('li', {}, step))), make('p', {}, request.note)),
    make('p', { class: 'quiet note' }, 'After you approve, Claude asks before each edit.'),
    row(button('Keep Planning', () => answer('keepPlanning')), button('Approve Plan', () => answer('approve'))),
  ],
};


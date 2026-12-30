import { afterAnswer } from './story/after-answer.js';
import { awakeTile } from './view/awake.js';
import { cardTime } from './story/card-time.js';
import { createNotch } from './view/notch.js';
import { createStore } from './core/store.js';
import { firstRequest } from './story/first-request.js';
import { followRelease } from './page/release.js';
import { glance } from './hub/glance.js';
import { initialHub, reduceHub } from './hub/hub.js';
import { isKeptAwake } from './hub/world.js';
import { keepFresh } from './page/fresh.js';
import { letEnter, watchSections } from './page/arrival.js';
import { listen } from './view/touch.js';
import { offerLink } from './page/share.js';
import { playProgress } from './page/progress.js';
import { realClock as clock } from './core/clock.js';
import { restOfReader } from './page/rest.js';
import { scenes } from './story/scenes.js';
import { tellTwice } from './page/twice.js';

/** How long the words of what is over stand in the closed notch. */
const WORDS_STAND = 8000;

/** The only place that knows all parts of the page. It joins them and decides nothing else. */
const store = createStore(reduceHub, initialHub), { send } = store;
const find = (selector) => document.querySelector(selector);
const stillness = matchMedia('(prefers-reduced-motion: reduce)');

const first = firstRequest({ clock, send, isAtRest: restOfReader(clock), isAtTop: () => scrollY < innerHeight / 3 }), next = afterAnswer({ clock, send });
const stage = scenes({ send, isFirstRequestOver: () => first.measured.askedAt !== null });

function answer(kind) {
  const { request } = store.state.world;
  if (!request) return;
  if (request.id === 'permission') first.wasAnswered(kind);
  send({ type: 'answers', answer: kind });
  next.wasAnswered(request.session, kind);
}

const root = find('#notch');
const notch = createNotch({ root, send, answer, clock, isStill: () => stillness.matches });
const time = cardTime({ clock, tell: (words) => notch.tellTime(words), isOver: () => answer('leave') });

notch.follow(store);
listen({ root, notch, store, clock });

/** What follows from a change: the time of a card, words that have stood long enough, a session that is asked anew. */
let forgetWords = () => {};
store.subscribe((hub, before) => {
  const isCard = hub.surface.page === 'attention', wasCard = before.surface.page === 'attention';
  if (isCard && (!wasCard || hub.world.request !== before.world.request)) time.start(hub.world.request.kind, hub.world.request);
  if (!isCard && wasCard) time.stop();
  if (hub.world.request && hub.world.request !== before.world.request) next.askedAgain(hub.world.request.session);
  const now = glance(hub.world)?.what, then = glance(before.world)?.what;
  if (now !== then) {
    forgetWords();
    forgetWords = now ? clock.after(WORDS_STAND, () => send({ type: 'wasTold', what: now })) : () => {};
  }
});

/** The switch on the page and the one in the hub are the same. */
const awakeSection = find('#awake'), awake = awakeTile('awake-on-page', (choice) => send({ type: 'keepsAwake', choice }));
find('[data-awake-switch]').replaceChildren(awake.element);
function tellAwake({ world }) {
  const isAwake = isKeptAwake(world);
  awake.update(world);
  awakeSection.dataset.awake = isAwake ? 'on' : 'off';
  find('[data-awake-word]').textContent = isAwake ? 'stays awake' : 'may sleep';
}
store.subscribe(tellAwake);
tellAwake(store.state);

const twice = tellTwice({ section: find('#twice'), measured: first.measured, clock });
store.subscribe((hub, before) => { if (hub.world.request !== before.world.request) twice(); });
const showProgress = playProgress({ section: find('#script'), send });

watchSections(document, (section) => {
  if (section === 'twice') { first.hurry(); twice(); }
  stage.arrives(section);
  if (section === 'script') { send({ type: 'settles' }); showProgress(); } else send({ type: 'hides' });
}, clock);

/** Whoever came into the notch by a key from a button of the page is put back on it when the notch closes. */
let cameFrom = null;
store.subscribe((hub, before) => {
  if (hub.surface.page || !before.surface.page) return;
  if (root.contains(document.activeElement)) cameFrom?.focus({ preventScroll: true });
  cameFrom = null;
});

document.addEventListener('click', (event) => {
  const wish = event.target.closest('[data-wish]');
  if (!wish) return;
  stage.wishes(wish.dataset.wish);
  if (!store.state.surface.page || event.detail !== 0) return;
  cameFrom = wish; // by a key: the keyboard goes along
  notch.focusContent();
});

offerLink(document);
letEnter(document);
followRelease(document);
keepFresh(document);
first.begin();

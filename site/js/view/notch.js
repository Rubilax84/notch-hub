import { card, TITLES } from './cards.js';
import { closedForm, createShape } from './shape.js';
import { createLight } from './light.js';
import { glance, spoken } from '../hub/glance.js';
import { icon, make } from './dom.js';
import { PAGES } from './pages.js';

/** How long the edge stands in place of a breath where nothing may move. */
const STILLNESS = 2800;

/**
 * Draws the hub into the notch of the page and tells what is pressed in it. It decides nothing: `send` takes events of the hub,
 * `answer` what was pressed on a card.
 */
export function createNotch({ root, send, answer, clock, isStill }) {
  const symbol = make('span', { class: 'symbol' }), count = make('span', { class: 'count' }), title = make('span', { class: 'what' }), state = make('span', { class: 'state' });
  const words = make('span', { class: 'words' }, title, state), line = make('span', { class: 'line-of-progress' }, make('i'));
  const shut = make('button', { type: 'button', class: 'shut', 'aria-expanded': 'false', 'aria-controls': 'hub' }, make('span', { class: 'beside-camera' }, symbol, count), words, line);
  const back = make('button', { type: 'button', class: 'back', 'aria-label': 'Back', onclick: () => send({ type: 'goesBack' }) }, icon('chevron-left')), name = make('span', { class: 'name' });
  const fold = make('button', { type: 'button', class: 'fold', 'aria-label': 'Close the hub', onclick: () => send({ type: 'pressedElsewhere' }) }, icon('chevron-up'));
  const content = make('div', { class: 'content' }), open = make('div', { class: 'open', id: 'hub', hidden: true }, make('div', { class: 'head' }, back, name, make('span', { class: 'gap' }), fold), content);
  const left = make('i', { class: 'flare flare-left' }), right = make('i', { class: 'flare flare-right' }), body = make('div', { class: 'body' }, shut, open);
  const light = make('div', { class: 'halo', 'aria-hidden': 'true' }), shade = make('div', { class: 'shade', 'aria-hidden': 'true' }), edge = make('i', { class: 'edge', 'aria-hidden': 'true' });
  const news = make('p', { class: 'sr-only', role: 'status' });
  root.replaceChildren(light, shade, left, right, body, edge, news);

  const shape = createShape({ body, left, right }, isStill), glow = createLight(light);
  let shown = { key: null, update: null, tellTime: null }, wasOpen = false, heard = null, litFor = null, stillTone = null, endStill = () => {};

  function draw(hub) {
    const isOpen = hub.surface.page !== null, telling = glance(hub.world), stood = wasOpen ? body.offsetHeight : 0;
    if (isOpen) drawOpen(hub); else drawClosed(telling);
    swap(isOpen);
    const form = isOpen ? { width: body.offsetWidth, height: open.offsetHeight, flare: 10, radius: 16 } : closedForm(telling);
    body.style.height = `${Math.max(form.height, stood, 60)}px`;
    body.style.setProperty('--seen', `${form.height}px`);
    shape.become(form, isOpen, wasOpen);
    drawLight(hub, isOpen, telling, form);
    shade.style.height = `${isOpen ? form.height : 32}px`;
    root.dataset.state = isOpen ? 'open' : 'closed';
    wasOpen = isOpen;
  }

  function drawClosed(telling) {
    shut.setAttribute('aria-label', `${spoken(telling)} Open Notch Hub`);
    if (!telling) { symbol.replaceChildren(); count.textContent = ''; }
    else {
      if (symbol.dataset.name !== telling.symbol || !symbol.firstChild) { symbol.replaceChildren(icon(telling.symbol)); symbol.dataset.name = telling.symbol; }
      count.textContent = telling.progress === undefined ? telling.count : '';
    }
    shut.className = `shut tone-${telling?.tone ?? 'none'}`;
    words.hidden = !telling?.title;
    if (telling?.title) { title.textContent = telling.title; state.textContent = telling.state; }
    line.hidden = telling?.progress === undefined;
    if (!line.hidden) line.firstChild.style.setProperty('--share', telling.progress);
  }

  function drawOpen({ world, surface }) {
    const key = surface.page === 'attention' ? `card/${world.request.id}` : surface.page;
    if (shown.key !== key) {
      const isSwap = wasOpen;
      if (surface.page === 'attention') {
        const session = world.sessions.find((s) => s.id === world.request.session), made = card(world.request, session, answer);
        shown = { key, update: null, tellTime: made.tellTime, element: made.element };
        name.textContent = TITLES[world.request.kind];
      } else {
        const page = PAGES[surface.page], made = page.draw(send);
        shown = { key, update: made.update, tellTime: null, element: made.element };
        name.textContent = page.title;
      }
      shown.element.tabIndex = -1;
      const hadFocus = isSwap && content.contains(document.activeElement);
      content.replaceChildren(shown.element);
      content.scrollTop = 0;
      if (hadFocus) shown.element.focus({ preventScroll: true });
      if (isSwap && !isStill()) content.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 240, delay: 60, fill: 'backwards', easing: 'ease-out' });
    }
    back.hidden = surface.page === 'overview' || surface.page === 'attention';
    shown.update?.(world);
  }

  /** The old view is gone before it can be seen stretched, the new one comes when there is room for it. */
  function swap(isOpen) {
    if (isOpen === wasOpen) return;
    const hadFocus = root.contains(document.activeElement);
    open.hidden = !isOpen;
    shut.hidden = isOpen;
    shut.setAttribute('aria-expanded', String(isOpen));
    if (!isOpen) shown = { key: null, update: null, tellTime: null };
    if (hadFocus && !isOpen) shut.focus({ preventScroll: true });
    if (isStill()) return;
    if (isOpen) open.animate([{ opacity: 0, transform: 'scale(0.55)' }, { opacity: 1, transform: 'none' }], { duration: 300, delay: 40, fill: 'backwards', easing: 'cubic-bezier(0.22, 1, 0.36, 1)' });
    else shut.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 220, delay: 140, fill: 'backwards', easing: 'ease-out' });
  }

  function drawLight(hub, isOpen, telling, form) {
    const { happening } = hub.world, isNews = happening && happening.number !== heard;
    heard = happening?.number ?? null;
    if (isOpen) { endStill(); stillTone = null; glow.end(); }
    else {
      for (const [side, value] of Object.entries({ width: form.width + 2 * form.flare, height: form.height })) light.style.setProperty(`--${side}`, `${value}px`);
      if (isNews) { litFor = telling?.what; lightUp(happening, () => draw(hubNow())); }
      else if (glow.isBreathing && telling?.what !== litFor) glow.end(); // it was for what is over
      glow.glow(telling?.lasting ?? null);
    }
    const tone = isOpen || glow.isBreathing ? null : telling?.lasting ?? stillTone;
    edge.className = `edge ${tone ? `edge-${tone}` : ''}`;
    edge.style.width = `${form.width}px`;
    edge.style.height = `${form.height}px`;
  }

  function lightUp(happening, whenOver) {
    if (!isStill()) return glow.breathe(happening, whenOver);
    endStill();
    stillTone = happening.tone;
    endStill = clock.after(STILLNESS, () => { stillTone = null; whenOver(); });
    return undefined;
  }

  let hubNow = () => null;

  return {
    /** Follows a store that has `state` and `subscribe`. */
    follow(store) {
      hubNow = () => store.state;
      store.subscribe((hub, before) => {
        draw(hub);
        const { happening, request } = hub.world;
        if (before.world.request && !request) news.textContent = 'Answered. The agent goes on.';
        else if (happening !== before.world.happening) news.textContent = hub.surface.cameByItself && request ? `${spoken(glance(hub.world))} The card is open in the notch, at the beginning of the page.` : spoken(glance(hub.world));
      });
      draw(store.state);
      addEventListener('resize', () => draw(store.state));
    },
    tellTime(text) { shown.tellTime?.(text); },
    focusContent() { shown.element?.focus({ preventScroll: true }); },
    closed: shut, body,
  };
}

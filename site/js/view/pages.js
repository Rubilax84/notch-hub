import { awakeTile } from './awake.js';
import { badge, bar, ring, tileHead, twoRings } from './parts.js';
import { buildTile, heldBackTile, limitsTile, LOOKS, macTile, programTile, reviewTile, sessionsTile, waitingTile } from './tiles.js';
import { icon, make } from './dom.js';
import { HELD_BACK, LIMITS, MAC, RESTING_PROGRAM } from './figures.js';
import { REQUESTS } from '../story/cast.js';

/**
 * The pages of the open hub. Each has its title and `draw`, which gives an element and, where something on it can change, `update`.
 * A further page is one more entry here.
 */
export const PAGES = {
  overview: { title: 'Notch Hub', draw: overview },
  mac: { title: 'Mac', draw: mac },
  limits: { title: 'Limits', draw: limits },
  sessions: { title: 'Sessions', draw: sessions },
  code: { title: 'Code', draw: code },
  envai: { title: 'envai', draw: heldBack },
};

const tiles = (...content) => make('div', { class: 'tiles' }, content);

/** The content is made anew when what it shows has changed, and else left alone, so that the keyboard keeps its place. */
function redrawn(parts, isOther) {
  const element = tiles();
  let shown = null;
  return {
    element,
    update(world) {
      if (shown && !isOther(shown, world)) return;
      shown = world;
      const place = [...element.querySelectorAll('button')].indexOf(document.activeElement);
      element.replaceChildren(...parts(world));
      if (place >= 0) (element.querySelectorAll('button')[place] ?? element.closest('[tabindex]'))?.focus({ preventScroll: true });
    },
  };
}

/** Alerts first, the thin line in their colour, Mac and Limits, then the rest. */
function overview(send) {
  const open = (page) => () => send({ type: 'opens', page });
  return redrawn((world) => {
    const waiting = world.sessions.filter((s) => s.status === 'waiting'), others = world.sessions.filter((s) => s.status !== 'waiting').reverse();
    const isBroken = world.build.state === 'failed' && !world.build.isPutAway;
    const alerts = [
      ...waiting.map((s) => waitingTile(s, () => send(world.request?.session === s.id ? { type: 'opens', page: 'attention' } : { type: 'asks', request: requestOf(s.id), isShown: 'asWished' }))),
      isBroken && buildTile(open('code'), () => send({ type: 'putsBuildAway' })),
    ].filter(Boolean);
    return [
      ...alerts, alerts.length > 0 && make('i', { class: `alert-line ${waiting.length ? 'fill-orange' : 'fill-red'}` }),
      make('div', { class: 'halves' }, macTile(world, open('mac')), limitsTile(open('limits'))),
      !isBroken && reviewTile(open('code')), programTile(world.program ?? RESTING_PROGRAM), heldBackTile(open('envai')), others.length > 0 && sessionsTile(others, open('sessions')),
    ].filter(Boolean);
  }, (a, b) => a !== b);
}

/** A session that waits without a card was given back to its agent; opened again it asks the same. */
const requestOf = (session) => Object.values(REQUESTS).find((request) => request.session.id === session);

function mac(send) {
  const awake = awakeTile('awake-in-hub', (choice) => send({ type: 'keepsAwake', choice }));
  const dial = (share, colour, symbol, text, name) => make('div', { class: 'dial' }, make('span', { class: 'dial-face' }, ring(share, colour, { size: 74, width: 6 }), make('span', {}, icon(symbol, `tone-${colour}`), make('b', {}, text))), name);
  return {
    element: tiles(
      make('div', { class: 'tile tint-mac dials' }, dial(0.38, 'blue', 'cpu', `${MAC.processor}%`, 'Processor'), dial(0.74, 'yellow', 'thermometer', `${MAC.heat}°`, 'Heat'), dial(0.66, 'purple', 'memory', `${MAC.memory} GB`, 'Memory'), dial(0.44, 'green', 'bolt', `${MAC.power} W`, 'Power')),
      make('div', { class: 'tile tint-jobs jobs' }, MAC.jobs.map((job) => make('div', { class: 'job' }, badge(job.symbol, job.plate), make('div', {},
        make('span', { class: 'row' }, make('strong', {}, job.name), job.place && make('span', { class: 'quiet' }, job.place), make('span', { class: 'gap' }), make('b', { class: `tone-${job.bar}` }, job.cores)), bar(job.share, job.bar))))),
      awake.element),
    update: awake.update,
  };
}

function limits() {
  const row = (name, share, resets, colour, isNear) => make('div', { class: 'limit' }, make('span', { class: 'row' }, make('span', {}, name), make('span', { class: 'gap' }), make('span', { class: 'quiet' }, resets), make('b', { class: isNear ? 'tone-yellow' : null }, `${Math.round(share * 100)}%`)), bar(share, colour));
  return {
    element: tiles(LIMITS.map((limit, i) => make('div', { class: 'tile tint-limits owner' }, twoRings(limit, 48), make('div', {},
      make('span', { class: 'row' }, make('strong', {}, limit.name), limit.login && make('span', { class: 'quiet' }, limit.login), make('span', { class: 'gap' }), i === 0 && make('span', { class: 'quiet' }, 'used')),
      row('5 hours', limit.hours, 'Resets 01:22', limit.colours[1], limit.isNear), row('Week', limit.week, 'Resets Fri 06:59', limit.colours[0]))))),
  };
}

function sessions(send) {
  return redrawn((world) => {
    const order = ['waiting', 'working', 'stopped', 'finished'], sorted = [...world.sessions].sort((a, b) => order.indexOf(a.status) - order.indexOf(b.status));
    const groups = [['waiting', sorted.filter((s) => s.status === 'waiting')], ['sessions', sorted.filter((s) => s.status !== 'waiting')]].filter(([, of]) => of.length);
    if (!groups.length) return [make('p', { class: 'tile tint-sessions quiet nothing' }, 'No sessions are running.')];
    return groups.map(([tint, of]) => make('div', { class: `tile tint-${tint} entries` }, of.map((s) => {
      const look = LOOKS[s.status], hasResult = s.status === 'stopped' || s.status === 'finished';
      return make('div', { class: 'entry' }, badge(look.symbol, look.plate),
        make('span', { class: 'names' }, make('strong', {}, s.name), make('span', { class: 'quiet' }, s.place)), make('span', { class: 'gap' }),
        make('span', { class: 'names ends' }, make('span', { class: s.status === 'stopped' ? 'tone-rose' : null }, look.title), s.cause && make('span', { class: 'quiet' }, s.cause)),
        hasResult && make('button', { type: 'button', class: 'cross', 'aria-label': `Clear ${s.name}`, onclick: () => send({ type: 'clears', id: s.id }) }, icon('cross')));
    })));
  }, (a, b) => a.sessions !== b.sessions);
}

function code() {
  const group = (tint, tone, symbol, title, plate, rows) => make('div', { class: `tile tint-${tint} entries` }, tileHead(symbol, title, tone),
    rows.map(([name, place, state, time]) => make('div', { class: 'entry' }, badge(plate[0], plate[1]), make('span', { class: 'names' }, make('strong', {}, name), make('span', { class: 'quiet' }, place)), make('span', { class: 'gap' }),
      make('span', { class: 'names ends' }, state && make('span', { class: `tone-${tone}` }, state), make('span', { class: 'quiet' }, time)))));
  return redrawn(({ build }) => [
      build.state === 'failed' && group('failure', 'rose', 'tools', 'Needs fixing', ['cross', 'failure'], [['main', 'acme/shop', 'Build failed', '2 min. ago']]),
      group('review', 'lilac', 'eye', 'Waiting for your review', ['eye', 'review'], [['Pay by card in two steps', 'acme/shop #40', null, 'Updated 12 min. ago'], ['Larger pictures', 'acme/shop #38', null, 'Updated 2 hr. ago']]),
      group('done', 'green', 'merge', 'Ready to merge', ['merge', 'done'], [['Faster search', 'acme/shop #35', null, 'Updated 25 min. ago']]),
    ].filter(Boolean), (a, b) => a.build.state !== b.build.state);
}

function heldBack() {
  return {
    element: tiles(
      HELD_BACK.map(({ name, why, when }) => make('div', { class: 'tile tint-idle entry held' }, badge('shield', 'guard', 26), make('span', { class: 'names' }, make('strong', {}, name), make('span', { class: 'quiet' }, `${why} · ${when}`)))),
      make('p', { class: 'tile tint-guard' }, 'envai moved these skills away before an agent could use them. Read one to its end, and you can put it back.')),
  };
}

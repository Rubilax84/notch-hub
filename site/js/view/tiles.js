import { badge, bar, pill, tileHead, twoRings } from './parts.js';
import { icon, make, makeSvg } from './dom.js';
import { HELD_BACK, LIMITS, MAC } from './figures.js';
import { isKeptAwake } from '../hub/world.js';

/** How a session looks in each of its states: its symbol, the plate under it, and its state in a word. */
export const LOOKS = {
  waiting: { symbol: 'hand', plate: 'waiting', tone: 'orange', title: 'Waiting for you', short: 'Waiting' },
  working: { symbol: 'sparkles', plate: 'working', tone: 'cyan', title: 'Working', short: 'Working' },
  stopped: { symbol: 'exclamation', plate: 'failure', tone: 'rose', title: 'Stopped', short: 'Stopped' },
  finished: { symbol: 'check', plate: 'done', tone: 'green', title: 'Done', short: 'Done' },
};

/** A tile that is a button from edge to edge and leads to its page. */
const pageTile = (tint, label, open, ...content) => make('button', { type: 'button', class: `tile tint-${tint} leads`, 'aria-label': label, onclick: open }, content);

export function waitingTile(session, open) {
  return make('div', { class: 'tile tint-waiting waiting' }, badge('hand', 'waiting', 34),
    make('div', { class: 'names' }, make('strong', {}, session.name), make('span', { class: 'quiet' }, `${session.agent} is waiting for you · ${session.place}`)),
    make('span', { class: 'gap' }), make('button', { type: 'button', class: 'capsule', 'aria-label': `Open ${session.name}`, onclick: open }, 'Open'));
}

export function buildTile(open, putAway) {
  return make('div', { class: 'stacked' },
    pageTile('failure', 'Build failed, main, shop, 2 minutes ago. Opens Code', open, badge('cross', 'failure', 26),
      make('span', { class: 'names' }, make('span', { class: 'name-line' }, make('strong', {}, 'Build failed'), make('span', { class: 'quiet' }, 'main')), make('span', { class: 'quiet' }, 'shop · 2 min. ago')),
      make('span', { class: 'gap' }), make('span', { class: 'pills' }, pill('eye', '2', 'lilac'), pill('merge', '1', 'green'))),
    make('button', { type: 'button', class: 'cross', 'aria-label': 'Mark as Seen', onclick: putAway }, icon('cross')));
}

/** The same tile when nothing is broken: it says what comes next, a review that is asked for. */
export function reviewTile(open) {
  return pageTile('review', 'Review requested, Pay by card in two steps, shop, 12 minutes ago. Opens Code', open, badge('eye', 'review', 26),
    make('span', { class: 'names' }, make('strong', {}, 'Review requested'), make('span', { class: 'quiet' }, 'Pay by card in two steps · shop')),
    make('span', { class: 'gap' }), make('span', { class: 'pills' }, pill('eye', '2', 'lilac'), pill('merge', '1', 'green')));
}

export function heldBackTile(open) {
  return pageTile('guard', `${HELD_BACK.length} things in quarantine. Opens envai`, open, badge('shield', 'guard', 26),
    make('span', { class: 'names' }, make('strong', {}, `${HELD_BACK.length} things in quarantine`), make('span', { class: 'quiet' }, `${HELD_BACK[0].name} ${HELD_BACK[0].why}`)));
}

export function macTile(world, open) {
  return pageTile('mac half', `Mac: ${MAC.processor}% busy, ${MAC.heat} degrees${isKeptAwake(world) ? ', kept awake' : ''}. Opens Mac`, open, wave(),
    make('span', { class: 'row' }, tileHead('cpu', 'Mac', 'cyan'), make('span', { class: 'gap' }), pill('thermometer', `${MAC.heat}°`, 'orange')),
    make('span', { class: 'row' }, make('span', { class: 'percent' }, String(MAC.processor), make('small', {}, '%')), make('span', { class: 'gap' }), isKeptAwake(world) && icon('cup', 'quiet')),
    make('span', { class: 'row half-foot' }, make('b', {}, MAC.heaviest.name), make('span', { class: 'gap' }), make('span', { class: 'quiet' }, MAC.heaviest.cores)));
}

export function limitsTile(open) {
  return pageTile('limits half', 'Limits: Claude work 93% used. Opens Limits', open,
    make('span', { class: 'row' }, tileHead('gauge', 'Limits', 'lilac'), make('span', { class: 'quiet' }, 'used')),
    make('span', { class: 'agents' }, LIMITS.map((limit) => make('span', { class: 'agent' }, twoRings(limit, 40),
      make('span', { class: 'names' }, make('b', { class: limit.isNear ? 'tone-yellow' : null }, `${Math.round(Math.max(limit.week, limit.hours) * 100)}%`), make('span', { class: 'quiet' }, limit.short))))));
}

export function programTile(program) {
  const isDone = program.progress >= 1;
  return make('div', { class: `tile tint-${isDone ? 'done' : 'program'} script-tile` },
    make('div', { class: 'row' }, badge('terminal', isDone ? 'done' : 'app', 26),
      make('div', { class: 'names' }, make('strong', {}, program.title), make('span', { class: 'quiet' }, `${program.from} (not verified)`)),
      make('span', { class: 'gap' }), make('b', { class: 'share' }, `${Math.round(program.progress * 100)}%`)),
    bar(program.progress, 'sky'));
}

export function sessionsTile(sessions, open) {
  return pageTile('sessions', `${sessions.map((s) => `${s.name}, ${LOOKS[s.status].title}`).join('. ')}. Opens Sessions`, open,
    sessions.map((s) => {
      const look = LOOKS[s.status];
      return make('span', { class: 'line' }, badge(look.symbol, look.plate), make('strong', {}, s.name), make('span', { class: 'quiet' }, s.place), make('span', { class: 'gap' }), make('span', { class: `tone-${look.tone}` }, look.short));
    }));
}

/** The last minute as a soft line over its own light. */
function wave() {
  const width = 215, height = 50, points = MAC.lastMinute.map((value, i, all) => [i / (all.length - 1) * width, height - value * height]);
  const line = points.slice(1).reduce((path, [x, y], i) => {
    const [fromX, fromY] = points[i], middle = (fromX + x) / 2;
    return `${path}C${middle.toFixed(1)} ${fromY.toFixed(1)} ${middle.toFixed(1)} ${y.toFixed(1)} ${x.toFixed(1)} ${y.toFixed(1)}`;
  }, `M0 ${points[0][1].toFixed(1)}`);
  return makeSvg('svg', { class: 'wave', viewBox: `0 0 ${width} ${height}`, preserveAspectRatio: 'none', 'aria-hidden': 'true' },
    makeSvg('path', { d: `${line}V${height}H0Z`, fill: 'url(#g-wave)' }), makeSvg('path', { d: line, fill: 'none', stroke: 'url(#g-blue)', 'stroke-width': '2.2', 'stroke-linecap': 'round' }));
}

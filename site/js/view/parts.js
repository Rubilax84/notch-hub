import { icon, make, makeSvg } from './dom.js';

/** The small pieces all tiles and cards of the hub are made of. */

export const badge = (symbol, plate, size = 24) => make('span', { class: `badge plate-${plate} badge-${size}` }, icon(symbol));

export const tileHead = (symbol, title, tone) => make('span', { class: `tile-head tone-${tone}` }, icon(symbol), title);

export const pill = (symbol, text, tone) => make('span', { class: `pill tone-${tone}` }, icon(symbol), make('b', {}, text));

export const button = (title, press, props = {}) => make('button', { type: 'button', class: 'capsule', onclick: press, ...props }, title);

export const bar = (share, colour) => make('span', { class: 'gauge' }, make('i', { class: `fill-${colour}`, vars: { share } }));

/** A ring from the top on: `share` of it in the colour, the rest its track. */
export function ring(share, colour, { size, width, className = '' }) {
  const radius = (size - width) / 2, middle = size / 2, around = 2 * Math.PI * radius;
  const circle = (props) => makeSvg('circle', { cx: middle, cy: middle, r: radius, fill: 'none', 'stroke-width': width, ...props });
  return makeSvg('svg', { class: `ring ${className}`.trim(), viewBox: `0 0 ${size} ${size}`, width: size, height: size, 'aria-hidden': 'true' },
    circle({ class: `track track-${colour}` }),
    circle({ stroke: `url(#g-${colour})`, 'stroke-linecap': 'round', 'stroke-dasharray': `${(around * share).toFixed(2)} ${around.toFixed(2)}`, transform: `rotate(-90 ${middle} ${middle})` }));
}

/** The week outside, the five hours inside. */
export function twoRings({ week, hours, colours }, size) {
  return make('span', { class: `rings rings-${size}` },
    ring(week, colours[0], { size, width: size * 0.12 }), ring(hours, colours[1], { size: size * 0.67, width: size * 0.1, className: 'inner' }));
}

import { CALM, LENGTH, life, power, shift } from './breath.js';
import { make } from './dom.js';

const HUES = { orange: 33, red: 0, green: 146, lilac: 267, yellow: 48 };

/** From the widest glow to the light right at the edge. The lower `fading`, the less a band pales as the light grows weak: it draws back to the edge. */
const BANDS = [{ name: 'far', fading: 1.3, white: 0 }, { name: 'mid', fading: 1.1, white: 2 }, { name: 'near', fading: 0.9, white: 6 }, { name: 'line', fading: 0.7, white: 14 }];

const colour = (hue, white, light = 1) => `hsl(${hue.toFixed(1)} 100% ${54 + white}% / ${light})`;

/** The shades along the edge at one moment. They stand still in their layer; two such layers that take turns make them flow. */
function shades(hue, white, time) {
  const stops = Array.from({ length: 13 }, (_, i) => { const by = shift(i / 12, time); return colour(hue + by, white, 0.7 + 0.3 * Math.sin(by)); });
  return `linear-gradient(90deg, ${stops.join(', ')})`;
}

/**
 * Draws the light round the closed notch into `element`: one breath for what has just happened, and a calm glow for what lasts.
 * Only opacity moves, and everything is handed to the browser at once: the page has nothing to do while it runs, and nothing afterwards.
 */
export function createLight(element) {
  const bands = BANDS.map((band) => {
    const calm = make('i'), first = make('i'), second = make('i'), whole = make('div', { class: `band band-${band.name}` }, calm, first, second);
    element.append(whole);
    return { ...band, whole, calm, first, second };
  });
  let running = [], isBreathing = false;

  function stop() {
    running.forEach((animation) => animation.cancel());
    running = [];
    isBreathing = false;
  }

  function rest(tone) {
    for (const { whole, calm, white, fading } of bands) {
      if (tone) calm.style.background = colour(HUES[tone], white);
      whole.style.opacity = tone ? CALM ** fading : 0;
    }
  }

  return {
    get isBreathing() { return isBreathing; },

    /** `whenOver` is told once the breath has come to its end by itself. */
    breathe({ tone, lasts }, whenOver) {
      stop();
      isBreathing = true;
      const times = Array.from({ length: 49 }, (_, i) => (i / 48) * LENGTH), hue = HUES[tone];
      const run = (target, value) => running.push(target.animate(times.map((t) => ({ opacity: value(t) })), { duration: LENGTH * 1000, fill: 'both' }));
      for (const { whole, calm, first, second, white, fading } of bands) {
        calm.style.background = colour(hue, white);
        first.style.background = shades(hue, white, 1);
        second.style.background = shades(hue, white, 2.65);
        run(whole, (t) => power(t, lasts) ** fading * (power(t, lasts) > 0 ? 1 : 0));
        run(first, (t) => life(t, lasts));
        run(second, (t) => life(t, lasts) * (0.5 - 0.5 * Math.cos(2 * Math.PI * 0.3 * t)));
      }
      const last = running.at(-1);
      last.finished.then(() => {
        if (running.at(-1) !== last) return;
        rest(lasts ? tone : null);
        stop();
        whenOver();
      }, () => {});
    },

    /** The calm glow of what lasts, `null` for none. A breath that runs is left to its end. */
    glow(tone) { if (!isBreathing) rest(tone); },

    /** At once: the hub opens. */
    end() { stop(); rest(null); },
  };
}

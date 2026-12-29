import { createLight } from './light.js';
import { make } from './dom.js';

/** How long the edge stands in place of a breath where nothing may move. */
const STILLNESS = 2800;

/** What is seen round the closed notch: its light, or a still edge in the same colour where nothing may move or the light is over. */
export function createSurround({ clock, isStill }) {
  const light = make('div', { class: 'halo', 'aria-hidden': 'true' }), edge = make('i', { class: 'edge', 'aria-hidden': 'true' }), glow = createLight(light);
  let heard = null, litFor = null, stillTone = null, endStill = () => {};

  /** `again` is called when the light has come to its end and the edge takes over. */
  function lightUp(happening, again) {
    if (!isStill()) { glow.breathe(happening, again); return; }
    endStill();
    stillTone = happening.tone;
    endStill = clock.after(STILLNESS, () => { stillTone = null; again(); });
  }

  return {
    light, edge,
    /** `form` is the notch as it now stands, `telling` what it says, `happening` the last thing that was worth a breath. */
    draw({ happening, telling, form, isOpen }, again) {
      const isNews = happening && happening.number !== heard;
      heard = happening?.number ?? null;
      if (isOpen) { endStill(); stillTone = null; glow.end(); }
      else {
        light.style.setProperty('--width', `${form.width + 2 * form.flare}px`);
        light.style.setProperty('--height', `${form.height}px`);
        if (isNews) { litFor = telling?.what; lightUp(happening, again); }
        else if (glow.isBreathing && telling?.what !== litFor) glow.end(); // it was for what is over
        glow.glow(telling?.lasting ?? null);
      }
      const tone = isOpen || glow.isBreathing ? null : telling?.lasting ?? stillTone;
      edge.className = `edge ${tone ? `edge-${tone}` : ''}`;
      edge.style.width = `${form.width}px`;
      edge.style.height = `${form.height}px`;
    },
  };
}

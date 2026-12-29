/** How long a card stands in front, and what it says of the time that is left: quietly in minutes, in seconds only in the last one. */
const STANDS = { permission: 60_000, question: 600_000, plan: 600_000 };

export function leftInWords(milliseconds) {
  const seconds = Math.ceil(milliseconds / 1000);
  return seconds > 60 ? `${Math.ceil(seconds / 60)} min` : `${seconds} s`;
}

/** Runs only while a card is in front. A card that was folded up goes on with what it had left. */
export function cardTime({ clock, tell, isOver }) {
  let callOff = () => {}, card = null, left = 0, since = 0;

  function step() {
    const now = clock.now();
    left -= now - since;
    since = now;
    if (left <= 0) { card = null; isOver(); return; }
    tell(leftInWords(left));
    callOff = clock.after(left > 60_000 ? left % 60_000 || 60_000 : left % 1000 || 1000, step);
  }

  function stop() {
    callOff();
    callOff = () => {};
    if (card && since) left -= clock.now() - since;
    since = 0;
  }

  return {
    /** `request` in front with a new `number` for each time it was asked. */
    start(kind, number) {
      stop();
      if (card !== number) { card = number; left = STANDS[kind]; }
      since = clock.now();
      step();
    },
    stop,
  };
}

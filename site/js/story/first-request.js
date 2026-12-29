import { REQUESTS, SESSIONS } from './cast.js';

/** How long the agent works before it asks, how soon it looks again when the visitor is on the move, and how long it goes on after a yes. */
export const TIMES = { beforeAsking: 7000, untilNextLook: 500, afterAnswer: 5000 };

/**
 * The one thing that happens by itself: an agent works while the visitor reads, asks once, and goes on when it was answered.
 * The card opens only before a visitor who is at rest at the top of the page; whoever reads further down is asked by the light and the words of the closed notch.
 * It measures how long the answer took, for the page to tell later. It draws nothing.
 */
export function firstRequest({ clock, send, isAtRest = () => true, isAtTop = () => true }) {
  const measured = { askedAt: null, answeredAt: null, answer: null, leftAt: null, cameByItself: false };
  let callOff = () => {};

  function ask(cameByItself) {
    if (measured.askedAt !== null) return;
    callOff();
    measured.askedAt = clock.now();
    measured.cameByItself = cameByItself;
    send({ type: 'asks', request: REQUESTS.permission, ...(cameByItself && { isShown: 'byItself' }) });
  }

  function askAtRest() {
    if (isAtRest()) ask(isAtTop()); else callOff = clock.after(TIMES.untilNextLook, askAtRest);
  }

  return {
    measured,
    begin() {
      send({ type: 'works', session: SESSIONS.checkout });
      callOff = clock.after(TIMES.beforeAsking, askAtRest);
    },
    /** The visitor has read on to where it is told of: it must have been asked by then, and nothing opens over what is being read. */
    hurry: () => ask(false),
    /** The first answer counts; the same card asked for again later is another story. Left to the agent, it was not answered. */
    wasAnswered(answer) {
      if (measured.askedAt === null || measured.answeredAt !== null) return;
      if (answer === 'leave') { measured.leftAt ??= clock.now(); return; }
      measured.answeredAt = clock.now();
      measured.answer = answer;
    },
  };
}

import { REQUESTS, SESSIONS } from './cast.js';

/** How long the agent works before it asks, and how long it goes on after a yes. */
export const TIMES = { beforeAsking: 7000, afterAnswer: 5000 };

/**
 * The one thing that happens by itself: an agent works while the visitor reads, asks once, and goes on when it was answered.
 * It measures how long the answer took, for the page to tell later. It draws nothing.
 */
export function firstRequest({ clock, send }) {
  const measured = { askedAt: null, answeredAt: null, answer: null, leftAt: null };
  let callOff = () => {};

  function ask() {
    if (measured.askedAt !== null) return;
    callOff();
    measured.askedAt = clock.now();
    send({ type: 'asks', request: REQUESTS.permission, isShown: 'byItself' });
  }

  return {
    measured,
    begin() {
      send({ type: 'works', session: SESSIONS.checkout });
      callOff = clock.after(TIMES.beforeAsking, ask);
    },
    /** The visitor is about to read on to where it is told of: it must have been asked by then. */
    hurry: ask,
    /** The first answer counts; the same card asked for again later is another story. Left to the agent, it was not answered. */
    wasAnswered(answer) {
      if (measured.askedAt === null || measured.answeredAt !== null) return;
      if (answer === 'leave') { measured.leftAt ??= clock.now(); return; }
      measured.answeredAt = clock.now();
      measured.answer = answer;
    },
  };
}

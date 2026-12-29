import { REQUESTS, SESSIONS } from './cast.js';

/** How long the agent works before it asks, how long after a yes, and how long a permission stands in front. */
export const TIMES = { beforeAsking: 7000, afterAnswer: 5000, permission: 60_000 };

/**
 * The one thing that happens by itself: an agent works while the visitor reads, asks once, and goes on when it was answered.
 * It measures how long the answer took, for the page to tell later. It draws nothing.
 */
export function firstRequest({ clock, send }) {
  const measured = { askedAt: null, answeredAt: null, answer: null };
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
    /** The first answer counts; the same card asked for again later is another story. */
    wasAnswered(answer) {
      if (measured.askedAt === null || measured.answeredAt !== null || answer === 'leave') return;
      measured.answeredAt = clock.now();
      measured.answer = answer;
    },
  };
}

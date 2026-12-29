import { TIMES } from './first-request.js';

/** What an agent does once it was answered: it goes on, and is done a little later. Given back or told to plan on, it is not. */
export function afterAnswer({ clock, send }) {
  const running = new Map();
  return {
    wasAnswered(session, answer) {
      running.get(session)?.();
      running.delete(session);
      if (answer === 'leave' || answer === 'keepPlanning') return;
      running.set(session, clock.after(TIMES.afterAnswer, () => {
        running.delete(session);
        send({ type: 'finishes', id: session });
      }));
    },
    /** Asked anew before it was done. */
    askedAgain(session) {
      running.get(session)?.();
      running.delete(session);
    },
  };
}

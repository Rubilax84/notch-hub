/** Time as the rest of the page knows it. Tests bring one of their own. */
export const realClock = {
  now: () => Date.now(),
  /** Runs `work` once, later. Returns a function that calls it off. */
  after(milliseconds, work) {
    const id = setTimeout(work, milliseconds);
    return () => clearTimeout(id);
  },
};

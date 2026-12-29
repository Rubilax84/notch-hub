/** A clock that stands until a test moves it. */
export function fakeClock(start = 0) {
  let now = start, next = 0;
  const waiting = new Map();
  return {
    now: () => now,
    after(milliseconds, work) {
      const id = next++;
      waiting.set(id, { at: now + milliseconds, work });
      return () => waiting.delete(id);
    },
    get isIdle() { return waiting.size === 0; },
    pass(milliseconds) {
      const end = now + milliseconds;
      for (;;) {
        const due = [...waiting].filter(([, w]) => w.at <= end).sort((a, b) => a[1].at - b[1].at)[0];
        if (!due) break;
        waiting.delete(due[0]);
        now = due[1].at;
        due[1].work();
      }
      now = end;
    },
  };
}

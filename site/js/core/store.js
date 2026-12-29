/** Holds one state, changes it by a pure function, and tells whoever listens. */
export function createStore(reduce, initial) {
  let state = initial;
  const listeners = new Set();
  return {
    get state() { return state; },
    send(event) {
      const before = state;
      state = reduce(before, event);
      if (state !== before) for (const listener of [...listeners]) listener(state, before, event);
    },
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
  };
}

/** How long the pointer has to rest on the notch, longer on its words, and to be gone from it (`PointerRest.swift`). */
const REST = 140, REST_ON_WORDS = 900, LEAVE = 300;
/** While it folds up, the notch draws away from under the pointer: that is no pointer that has come to it. */
const FOLDING = 420;
/** So far the page is read on before an open hub folds itself up. */
const READ_ON = 260;

/** Turns pointer, keys and scrolling into events of the hub. */
export function listen({ root, notch, store, clock }) {
  const { send } = store;
  let callOff = () => {}, openedAt = 0, foldedAt = -Infinity;
  const later = (time, type) => { callOff(); callOff = clock.after(time, () => send({ type })); };
  const isMouse = (event) => event.pointerType === 'mouse';

  notch.body.addEventListener('pointerover', (event) => {
    if (!isMouse(event)) return;
    if (store.state.surface.page) callOff();
    else if (clock.now() - foldedAt > FOLDING) later(event.target.closest('.words') ? REST_ON_WORDS : REST, 'pointerRested');
  });
  notch.body.addEventListener('pointerleave', (event) => { if (isMouse(event)) later(LEAVE, 'pointerLeft'); });
  notch.closed.addEventListener('click', (event) => {
    callOff();
    send({ type: 'pressed' });
    if (event.detail === 0) notch.focusContent(); // by a key: the keyboard goes along
  });
  notch.body.addEventListener('pointerdown', () => { if (store.state.surface.page && !store.state.surface.cameByItself) send({ type: 'pressed' }); });
  document.addEventListener('pointerdown', (event) => {
    const { page, cameByItself } = store.state.surface;
    if (page && !cameByItself && !root.contains(event.target) && !event.target.closest('[data-wish]')) send({ type: 'pressedElsewhere' });
  });
  document.addEventListener('keydown', (event) => { if (event.key === 'Escape' && store.state.surface.page) send({ type: 'escaped' }); });

  store.subscribe((hub, before) => {
    if (hub.surface.page && !before.surface.page) openedAt = scrollY;
    if (!hub.surface.page && before.surface.page) { callOff(); foldedAt = clock.now(); }
  });
  addEventListener('scroll', () => { if (store.state.surface.page && Math.abs(scrollY - openedAt) > READ_ON) send({ type: 'readOn' }); }, { passive: true });
}

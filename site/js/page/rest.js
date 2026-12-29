/** So long after the last movement the page is taken to stand still. A flick goes on by itself after the finger has left. */
const STILL = 900;

/** Tells whether the visitor is reading, and not on the way somewhere. */
export function restOfReader(clock, page = window) {
  let movedAt = -Infinity, isTouched = false;
  const moved = () => { movedAt = clock.now(); };
  const touch = (is) => () => { isTouched = is; moved(); };
  page.addEventListener('scroll', moved, { passive: true });
  page.addEventListener('touchstart', touch(true), { passive: true });
  for (const end of ['touchend', 'touchcancel']) page.addEventListener(end, touch(false), { passive: true });
  return () => !isTouched && clock.now() - movedAt >= STILL;
}

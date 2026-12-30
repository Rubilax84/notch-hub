/**
 * An open or a restored tab does not ask the site for anything, so after a publishing it would go on with the old page.
 * Whoever comes back to it gets the new one. Nothing is stored for this, and nothing asks while nobody comes back.
 */

/**
 * @param loadedAt the time of the page that is shown, or null where it has just been fetched: then the first answer is that time
 * @param served asks for the time of the page on the site; null where that cannot be had
 */
export function freshness({ loadedAt, served, reload }) {
  let known = loadedAt;
  return async function check() {
    const now = await served();
    if (now === null) return;
    if (known !== null && now > known) reload();
    known = now;
  };
}

/** @returns {Promise<null | number>} */
export async function timeOnSite(address, fetching = fetch) {
  try {
    const answer = await fetching(address, { method: 'HEAD', cache: 'no-store' });
    return answer.ok ? timeOf(answer.headers.get('last-modified')) : null;
  } catch { return null; } // without a net the page stays as it is
}

/** A page that was fetched just now is fresh. Only one brought back out of the browser's memory can be old already. */
export const loadedTime = (way, lastModified) => (way === 'back_forward' ? timeOf(lastModified) : null);

function timeOf(words) {
  const time = Date.parse(words ?? '');
  return Number.isNaN(time) ? null : time;
}

export function keepFresh(page, frame = window) {
  const way = frame.performance.getEntriesByType('navigation')[0]?.type;
  const check = freshness({
    loadedAt: loadedTime(way, page.lastModified),
    served: () => timeOnSite(frame.location.pathname),
    reload: () => frame.location.reload(),
  });
  page.addEventListener('visibilitychange', () => { if (page.visibilityState === 'visible') check(); });
  frame.addEventListener('pageshow', (event) => { if (event.persisted) check(); });
  frame.addEventListener('focus', check); // the tab was in sight all the time, on another display
  check();
}

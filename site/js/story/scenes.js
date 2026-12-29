import { REQUESTS, SESSIONS } from './cast.js';

/**
 * What the notch does for each section of the page, as events. A section that is reached tells its own thing once and quietly:
 * nothing opens by itself. A button of a section opens what it names, as often as it is pressed.
 */
const ARRIVALS = {
  answers: [{ type: 'works', session: SESSIONS.homepage }, { type: 'asks', request: REQUESTS.question }],
  code: [{ type: 'buildFails' }],
  mac: [{ type: 'limitIsNear' }],
  servers: [{ type: 'asks', request: REQUESTS.server }],
};

const WISHES = {
  permission: [{ type: 'asks', request: REQUESTS.permission, isShown: 'asWished' }],
  question: [{ type: 'asks', request: REQUESTS.question, isShown: 'asWished' }],
  plan: [{ type: 'asks', request: REQUESTS.plan, isShown: 'asWished' }],
  server: [{ type: 'asks', request: REQUESTS.server, isShown: 'asWished' }],
  waits: [{ type: 'asks', request: REQUESTS.permission }],
  stops: [{ type: 'stops', session: SESSIONS.query, cause: 'Too many requests' }],
  finishes: [{ type: 'works', session: SESSIONS.homepage }, { type: 'finishes', id: SESSIONS.homepage.id }],
  review: [{ type: 'reviewIsAsked' }],
  mac: [{ type: 'opens', page: 'mac' }],
  limits: [{ type: 'opens', page: 'limits' }],
  code: [{ type: 'buildFails' }, { type: 'opens', page: 'code' }],
  hub: [{ type: 'opens', page: 'overview' }],
};

/** The four lights are shown by the notch itself each time their word lies under it. */
const LIGHTS = new Set(['waits', 'stops', 'finishes', 'review']);

export function scenes({ send, isFirstRequestOver }) {
  const reached = new Set();
  let place = null;

  /** What another section has left open would stand before what this one tells. */
  function play(events) {
    send({ type: 'settles' });
    events.forEach(send);
  }

  return {
    arrives(section) {
      if (section === place) return;
      place = section;
      if (LIGHTS.has(section)) { if (isFirstRequestOver()) play(WISHES[section]); return; }
      const events = ARRIVALS[section];
      if (!events || reached.has(section) || !isFirstRequestOver()) return;
      reached.add(section);
      play(events);
    },
    wishes(name) {
      const events = WISHES[name];
      if (events) play(events);
    },
  };
}

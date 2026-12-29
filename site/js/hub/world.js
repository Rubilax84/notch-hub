/**
 * What goes on on the Mac of this page: sessions, one request at a time, a build, a script, the choice to stay awake.
 * It is the model of the hub without its look. Every change is an event, and nothing here knows the time or the page.
 */

/** How the light round the edge is to look for each thing that can happen. Only what waits or has failed leaves a glow. */
const LIGHT = {
  waiting: { tone: 'orange', lasts: true },
  stopped: { tone: 'red', lasts: true },
  buildFailed: { tone: 'red', lasts: true },
  finished: { tone: 'green', lasts: false },
  review: { tone: 'lilac', lasts: false },
  limit: { tone: 'yellow', lasts: false },
};

export const initialWorld = {
  sessions: [],
  /** The card in front: { id, kind, session, ... }. */
  request: null,
  /** { state: 'failed' | 'fine', isPutAway } of the build on main. */
  build: { state: 'fine', isPutAway: false },
  /** Whether a review that was asked for has not been seen yet. */
  hasNewReview: false,
  /** Whether the closed notch has still to tell of the limit that is nearly used up. */
  hasNewLimit: false,
  /** A script that shows how far it is: { title, from, progress, state }. */
  program: null,
  awake: 'off',
  /** Counts what has happened, and says how the edge lights up for the latest: { number, tone, lasts }. */
  happening: null,
  /** The last thing whose words have stood long enough. */
  told: null,
};

export function reduceWorld(world, event) {
  const change = changes[event.type];
  return change ? change(world, event) : world;
}

/** Whether any agent is at work: that is what "While Agents Work" asks. */
export const isAtWork = (world) => world.sessions.some((session) => session.status === 'working');

/** What came of the choice to keep the Mac awake. */
export function isKeptAwake(world) {
  return world.awake === 'always' || (world.awake === 'agents' && isAtWork(world));
}

const changes = {
  works: (world, { session }) => withSession(world, { ...session, status: 'working' }),

  asks(world, { request }) {
    const asked = withSession(world, { ...request.session, status: 'waiting' });
    return happens({ ...asked, request: { ...request, session: request.session.id } }, 'waiting');
  },

  /** `leave` gives the question back to the agent's own window, so its session goes on waiting. Any other answer lets it work. */
  answers(world, { answer }) {
    if (!world.request) return world;
    const id = world.request.session;
    return { ...world, request: null, sessions: world.sessions.map((s) => (s.id === id && answer !== 'leave' ? { ...s, status: 'working' } : s)) };
  },

  finishes: (world, { id }) => (has(world, id) ? happens(changed(world, id, { status: 'finished', isNew: true }), 'finished') : world),
  stops: (world, { session, cause }) => happens(withSession(world, { ...session, status: 'stopped', cause, isNew: true }), 'stopped'),
  clears: (world, { id }) => ({ ...world, sessions: world.sessions.filter((s) => s.id !== id) }),

  buildFails: (world) => happens({ ...world, build: { state: 'failed', isPutAway: false } }, 'buildFailed'),
  reviewIsAsked: (world) => happens({ ...world, hasNewReview: true }, 'review'),
  limitIsNear: (world) => happens({ ...world, hasNewLimit: true }, 'limit'),
  putsBuildAway: (world) => ({ ...world, build: { ...world.build, isPutAway: true } }),

  /** A script is no news: it has a line and no light. */
  shows: (world, { program }) => ({ ...world, program }),
  hides: (world) => (world.program ? { ...world, program: null } : world),
  keepsAwake: (world, { choice }) => (world.awake === choice ? world : { ...world, awake: choice }),
  wasTold: (world, { what }) => ({ ...world, told: what }),

  /** The hub was open: what has finished, stopped or come new is no news any more. It stays in the list. */
  wasSeen: (world) => ({ ...world, hasNewReview: false, hasNewLimit: false, sessions: world.sessions.map((s) => (s.isNew ? { ...s, isNew: false } : s)) }),

  /** The reader has gone on: whatever was still open was dealt with elsewhere. */
  settles(world) {
    const seen = changes.wasSeen(world);
    return {
      ...seen, request: null, program: null, build: { ...world.build, isPutAway: true },
      sessions: seen.sessions.map((s) => (s.status === 'waiting' ? { ...s, status: 'working' } : s)),
    };
  },
};

const has = (world, id) => world.sessions.some((s) => s.id === id);
const changed = (world, id, change) => ({ ...world, sessions: world.sessions.map((s) => (s.id === id ? { ...s, ...change } : s)) });

function withSession(world, session) {
  const fresh = { cause: undefined, isNew: false, ...session };
  return has(world, session.id) ? changed(world, session.id, fresh) : { ...world, sessions: [...world.sessions, fresh] };
}

function happens(world, what) {
  return { ...world, happening: { number: (world.happening?.number ?? 0) + 1, ...LIGHT[what] } };
}

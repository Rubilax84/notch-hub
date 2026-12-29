/**
 * What the closed notch says of the world: one thing, the most urgent, and how many of its kind there are.
 * The order is that of the app: who waits, what is broken, what has stopped, a warning, what is done, news, a script, work.
 */

/**
 * @returns {null | { what: string, symbol: string, tone: string, count: number, title?: string, state?: string,
 *   progress?: number, lasting?: string, page: string }}
 * `title` and `state` are the words under the camera, `lasting` the colour of the glow that stays, `page` what a click opens.
 */
export function glance(world) {
  const telling = rules.map((rule) => rule(world)).find(Boolean) ?? null;
  if (!telling || telling.lasting === 'orange' || telling.progress !== undefined || world.told !== telling.what) return telling;
  const { title, state, ...quiet } = telling; // its words have stood long enough
  return quiet;
}

/** The same as one sentence, for whoever listens. */
export function spoken(telling) {
  if (!telling) return 'Notch Hub. Nothing is going on.';
  if (telling.title) return `${telling.title}, ${telling.state}.`;
  return `${telling.count} ${telling.kind}.`;
}

const ofStatus = (world, status) => world.sessions.filter((s) => s.status === status);

const rules = [
  (world) => {
    const waiting = ofStatus(world, 'waiting');
    if (!waiting.length) return null;
    const first = waiting.find((s) => s.id === world.request?.session) ?? waiting[0];
    return {
      what: `waiting/${first.id}/${world.request?.id ?? ''}`, kind: 'waiting for you', symbol: 'hand', tone: 'orange', count: waiting.length,
      title: first.name, state: 'Waiting', lasting: 'orange', page: world.request ? 'attention' : 'overview',
    };
  },
  ({ build }) => build.state === 'failed' && !build.isPutAway
    ? { what: 'build', kind: 'to fix', symbol: 'tools', tone: 'rose', count: 1, title: 'Build on main', state: 'To fix', lasting: 'red', page: 'code' } : null,
  (world) => {
    const stopped = ofStatus(world, 'stopped').filter((s) => s.isNew);
    return stopped.length
      ? { what: `stopped/${stopped[0].id}`, kind: 'stopped', symbol: 'exclamation', tone: 'rose', count: stopped.length, title: stopped[0].name, state: 'Stopped', lasting: 'red', page: 'sessions' } : null;
  },
  ({ hasNewLimit }) => hasNewLimit
    ? { what: 'limit', kind: 'limit nearly used up', symbol: 'gauge', tone: 'yellow', count: 1, title: 'Claude work', state: '93% used', page: 'limits' } : null,
  (world) => {
    const done = ofStatus(world, 'finished').filter((s) => s.isNew);
    return done.length
      ? { what: `finished/${done.at(-1).id}`, kind: 'done', symbol: 'check', tone: 'green', count: done.length, title: done.at(-1).name, state: 'Done', page: 'sessions' } : null;
  },
  ({ hasNewReview }) => hasNewReview
    ? { what: 'review', kind: 'review asked', symbol: 'eye', tone: 'lilac', count: 1, title: 'Larger pictures', state: 'Review', page: 'code' } : null,
  ({ program }) => program
    ? { what: `program/${program.title}`, kind: 'script', symbol: 'hammer', tone: 'sky', count: 1, title: program.title, state: `${Math.round(program.progress * 100)}%`, progress: program.progress, page: 'overview' } : null,
  (world) => {
    const working = ofStatus(world, 'working').length;
    return working ? { what: 'working', kind: 'working', symbol: 'sparkles', tone: 'cyan', count: working, page: 'overview' } : null;
  },
];

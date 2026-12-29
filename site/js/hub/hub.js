import { glance } from './glance.js';
import { closed, reduceSurface } from './surface.js';
import { initialWorld, reduceWorld } from './world.js';

/** The whole hub: what goes on, and how the notch stands. This is the only place that knows both. */
export const initialHub = { world: initialWorld, surface: closed };

export function reduceHub(hub, event) {
  const world = reduceWorld(hub.world, event);
  const context = { hasRequest: world.request !== null, leadsTo: glance(world)?.page };
  const surface = reduceSurface(hub.surface, event, context);
  const isLookedAt = surface.page !== null && surface.page !== 'attention' && hub.surface.page !== surface.page;
  const after = isLookedAt ? reduceWorld(world, { type: 'wasSeen' }) : world;
  return after === hub.world && surface === hub.surface ? hub : { world: after, surface };
}

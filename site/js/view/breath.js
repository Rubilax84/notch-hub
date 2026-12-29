/**
 * The light along the edge as numbers, taken over from the app (`Breath.swift`): two breaths, while shades of one colour flow
 * from the middle to both sides. What lasts goes over into a calm glow, all else goes out. Drawn elsewhere.
 */
const START = 0.3, FIRST_TOP = 1.25, BETWEEN = 2.2, SECOND_TOP = 3.15, SPREAD = 0.055;
export const LENGTH = 4.75, CALM = 0.6;

/** How bright all of it is, 0 to 1, `time` in seconds. */
export function power(time, lasts) {
  if (time < FIRST_TOP) return ease(START, FIRST_TOP, time);
  if (time < BETWEEN) return 1 - 0.5 * ease(FIRST_TOP, BETWEEN, time);
  if (time < SECOND_TOP) return 0.5 + 0.5 * ease(BETWEEN, SECOND_TOP, time);
  return 1 - (lasts ? 1 - CALM : 1) * ease(SECOND_TOP, LENGTH, time);
}

/** How much the shades are seen: they end in one calm colour where the glow stays. */
export const life = (time, lasts) => (lasts ? 1 - ease(SECOND_TOP, LENGTH, time) : 1);

/** Degrees by which the colour at one place of the edge, 0 to 1, lies beside that of the state. */
export function shift(place, time) {
  const fromMiddle = Math.abs(place - 0.5) * 2;
  const flow = Math.sin(2 * Math.PI * (fromMiddle * 1.1 - time * 0.3)), slow = Math.sin(2 * Math.PI * (place * 1.7 + time * 0.2) + 1.3);
  return 360 * SPREAD * (0.65 * flow + 0.35 * slow);
}

function ease(from, to, time) {
  const share = Math.min(Math.max((time - from) / (to - from), 0), 1);
  return share * share * (3 - 2 * share);
}

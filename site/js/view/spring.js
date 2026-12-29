/** The curves of the app (`Motion.swift`) for the browser: its spring as a list of points that `linear()` takes. */
export function spring({ seconds, bounce }) {
  const damping = 1 - bounce, speed = 2 * Math.PI / seconds, last = seconds * (bounce > 0 ? 1.7 : 1.5), steps = 40;
  const place = (t) => {
    if (damping >= 1) return 1 - Math.exp(-speed * t) * (1 + speed * t);
    const own = speed * Math.sqrt(1 - damping * damping);
    return 1 - Math.exp(-damping * speed * t) * (Math.cos(own * t) + damping * speed / own * Math.sin(own * t));
  };
  const points = Array.from({ length: steps }, (_, i) => place(i / (steps - 1) * last).toFixed(4));
  points[0] = '0';
  points[steps - 1] = '1';
  return { duration: last * 1000, easing: `linear(${points.join(', ')})` };
}

export const OPENING = spring({ seconds: 0.46, bounce: 0.2 }), CLOSING = spring({ seconds: 0.36, bounce: 0 }), CHANGE = spring({ seconds: 0.32, bounce: 0 });

/** Browsers from before `linear()` get a plain curve of the same length. */
export function animate(element, frames, { duration, easing, ...more }) {
  try {
    return element.animate(frames, { duration, easing, ...more });
  } catch {
    return element.animate(frames, { duration, easing: 'cubic-bezier(0.22, 1, 0.36, 1)', ...more });
  }
}

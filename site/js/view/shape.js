import { animate, CHANGE, CLOSING, OPENING } from './spring.js';

/** How far the black goes on above the edge of the screen: Safari leaves the notch a point too low after the page was pulled down. */
const ABOVE = 40;

/** Sizes of the closed notch in points, those of a MacBook Pro as the app has them (`SurfaceLayout.swift`). */
const CAMERA = { width: 185, height: 32 }, SIDE = 28, WORDS = 20, LINE = 7, EDGE = 4;

/** How large the closed notch is for what it tells. */
export function closedForm(telling) {
  if (!telling) return { width: CAMERA.width, height: CAMERA.height, flare: 0, radius: 9 };
  const strip = Math.max((telling.title ? WORDS : 0) + (telling.progress === undefined ? 0 : LINE), telling.lasting ? EDGE : 0);
  return { width: CAMERA.width + 2 * SIDE, height: CAMERA.height + strip, flare: 6, radius: 9 };
}

/** What a cut leaves of a body of this size: the way back from the clip path of the browser, which may be caught in the middle of a move. */
export function formOf(clip, body) {
  const [insets, corners] = clip.slice(6, -1).split('round').map((part) => part.trim().split(/\s+/).map(parseFloat));
  const [top, side = top, bottom = top] = insets, radius = corners[2] ?? corners[0];
  return { width: body.width - 2 * side, height: body.height - bottom, radius: Math.max(radius, 0) };
}

/**
 * Cuts the black body to its form and lets the form go over into another. The body itself is as large as the open hub from the beginning,
 * so nothing in it is laid out while it moves; the two curves at the top travel with its edges.
 */
export function createShape({ body, left, right }, isStill) {
  let stood = null, running = [];

  const cut = ({ width, height, radius }) => `inset(-${ABOVE}px ${(body.offsetWidth - width) / 2}px ${Math.max(body.offsetHeight - height, 0)}px ${(body.offsetWidth - width) / 2}px round 0px 0px ${radius}px ${radius}px)`;
  const at = (side, { width, flare }) => `translateX(${side * (width / 2)}px) scale(${flare / 10})`;

  return {
    /** `isOpen` tells which of the curves it takes: out of the notch, back into it, or from one closed form to another. */
    become(form, isOpen, wasOpen) {
      const before = stood && { clip: cut(formOf(getComputedStyle(body).clipPath, stood)), left: getComputedStyle(left).transform, right: getComputedStyle(right).transform };
      running.forEach((animation) => animation.cancel());
      running = [];
      stood = { width: body.offsetWidth, height: body.offsetHeight };
      const after = { clip: cut(form), left: at(-1, form), right: at(1, form) };
      body.style.clipPath = after.clip;
      left.style.transform = after.left;
      right.style.transform = after.right;
      if (!before || isStill()) return;
      const curve = isOpen === wasOpen ? CHANGE : isOpen ? OPENING : CLOSING;
      running = [
        animate(body, [{ clipPath: before.clip }, { clipPath: after.clip }], curve),
        animate(left, [{ transform: before.left }, { transform: after.left }], curve), animate(right, [{ transform: before.right }, { transform: after.right }], curve),
      ];
    },
  };
}

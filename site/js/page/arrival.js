/** A section has to stay under the notch for so long: whoever flicks past it sees no light for it. */
const STAY = 280;

/** Tells which section lies right under the notch, so that the notch never speaks of one while it hangs over another. */
export function watchSections(page, arrives, clock) {
  const under = new Set(), sections = [...page.querySelectorAll('[data-section]')];
  let callOff = () => {};
  const watcher = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting } of entries) if (isIntersecting) under.add(target); else under.delete(target);
    callOff();
    const first = sections.find((section) => under.has(section)); // side by side, the first one speaks
    if (first) callOff = clock.after(STAY, () => arrives(first.dataset.section));
  }, { rootMargin: '-18% 0px -81% 0px' });
  sections.forEach((section) => watcher.observe(section));
}

const GROUPS = '.field-words, .answers-words, .code-card, .mac-words, .awake-words, .servers-words, .script-words, .paper, .questions-head, .cards, .first, .foot-top';

/**
 * The words of a section come in as one, once, as soon as their first line is on the screen: put off for longer, or one line after the other,
 * they left holes before whoever scrolls fast. Pictures simply stand there.
 */
export function letEnter(page) {
  const come = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting } of entries) if (isIntersecting) { target.classList.add('is-in'); come.unobserve(target); }
  });
  const near = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting, boundingClientRect } of entries) {
      if (!isIntersecting) continue;
      near.unobserve(target);
      if (boundingClientRect.top < innerHeight) continue; // seen already: it stays as it is
      target.classList.add('enters');
      come.observe(target);
    }
  }, { rootMargin: '0px 0px 40% 0px' });
  page.querySelectorAll(GROUPS).forEach((group) => near.observe(group));
}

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

const GROUPS = '.field-words, .answers-words, .shade-field > div:last-child, .code-card, .mac-words, .awake-words, .servers-words, .script-words, .paper, .cards, .first, .foot-top';
const PICTURES = '.answers figure, .awake figure, .servers figure, .mac-words figure, .plate';

/** Parts of a section that come in one after the other, once. Everything stands there; only what is about to come up is put off for a moment. */
export function letEnter(page) {
  const come = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting } of entries) if (isIntersecting) { target.classList.add('is-in'); come.unobserve(target); }
  }, { rootMargin: '0px 0px -8% 0px' });
  const near = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting, boundingClientRect } of entries) {
      if (!isIntersecting) continue;
      near.unobserve(target);
      if (boundingClientRect.top < innerHeight) continue; // seen already: it stays as it is
      target.classList.add(target.matches(PICTURES) ? 'opens' : 'enters');
      come.observe(target);
    }
  }, { rootMargin: '0px 0px 40% 0px' });
  for (const part of page.querySelectorAll(`${PICTURES}, :is(${GROUPS}) > *`)) {
    part.style.setProperty('--turn', Math.min([...part.parentElement.children].indexOf(part), 5));
    near.observe(part);
  }
}

/** Tells once for each time a section comes to the middle of the screen. */
export function watchSections(page, arrives) {
  const watcher = new IntersectionObserver((entries) => {
    for (const entry of entries) if (entry.isIntersecting) arrives(entry.target.dataset.section);
  }, { rootMargin: '-45% 0px -45% 0px' });
  page.querySelectorAll('[data-section]').forEach((section) => watcher.observe(section));
}

/** Parts of a section that come in one after the other, once. What is in sight at the beginning stands there from the start. */
export function letEnter(page) {
  const groups = page.querySelectorAll('.field-words, .answers-words, .shade-field > div:last-child, .code-card, .mac-words, .awake-words, .servers-words, .script-words, .paper, .cards, .first, .foot-top');
  const parts = [...groups].flatMap((group) => [...group.children].map((part, turn) => ({ part, turn })));
  const pictures = [...page.querySelectorAll('.answers figure, .awake figure, .servers figure, .mac-words figure, .plate')];
  const watcher = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting } of entries) if (isIntersecting) { target.classList.add('is-in'); watcher.unobserve(target); }
  }, { rootMargin: '0px 0px -8% 0px' });
  for (const { part, turn } of parts) {
    if (pictures.includes(part)) continue;
    part.classList.add('enters');
    part.style.setProperty('--turn', Math.min(turn, 5));
    watcher.observe(part);
  }
  for (const picture of pictures) { picture.classList.add('opens'); watcher.observe(picture); }
  document.documentElement.classList.add('moves');
}

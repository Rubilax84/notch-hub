import { inShort } from '../core/duration.js';

/**
 * Tells how long the same request has waited in the notch and in the buried terminal, in the visitor's own time. Read once on arrival, it does not tick.
 * Whoever was asked only on the way here has waited for nothing yet: then the general words stay, and nothing moves under the eyes.
 */
export function tellTwice({ section, measured, clock }) {
  const buried = section.querySelector('.field-unseen'), find = section.querySelector('[data-find]');
  find.hidden = false;

  function tell() {
    if (!measured.cameByItself) return;
    const words = twiceInWords(measured, clock.now(), buried.dataset.found === 'yes');
    for (const place of ['notch', 'terminal']) {
      section.querySelector(`[data-twice="${place}"]`).textContent = words[place];
      const took = section.querySelector(`[data-took="${place}"]`);
      took.textContent = words[`${place}Took`];
      took.hidden = false;
    }
  }

  find.addEventListener('click', () => {
    if (buried.dataset.found === 'yes') return;
    buried.dataset.found = 'yes';
    find.hidden = true;
    tell();
  });
  return tell;
}

/** Both waits, large and in a sentence. The notch counts until it was answered or left, the terminal until it was found. */
export function twiceInWords({ askedAt, answeredAt, answer, leftAt = null }, now, isFound) {
  const end = answeredAt ?? leftAt, waited = inShort(now - askedAt);
  return {
    notchTook: end === null ? waited : inShort(end - askedAt),
    notch: answeredAt !== null ? `you said ${answer === 'deny' ? 'no' : 'yes'} that fast, and went on reading.`
      : leftAt !== null ? 'it asked for that long, then left the question to the terminal. Nothing was decided for you.'
        : 'it has been glowing that long. You can still answer up there.',
    terminalTook: waited,
    terminal: isFound ? 'it took you that long to find it. Nobody had told you.' : 'it has been waiting that long, and nobody has told you.',
  };
}

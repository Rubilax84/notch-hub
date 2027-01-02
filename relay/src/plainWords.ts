/**
 * What a user or an agent has written, as it may stand in a message: a name, or a question. Null if nothing of it can be read.
 *
 * In any language. What could be tapped, or be taken for more than words, is taken out: there is
 * no sign of a link, a mention, a command or markup, a dot joins no two words, and long numbers, long words and what looks like a key become "…".
 * The same rule as `PlainWords` in Sources/PhoneWords/PlainWords.swift, step by step. Both are held to test/sessionNames.json and test/questions.json.
 *
 * Signs are counted as code points. What has been through it once comes out of it the same.
 */
function plainWords(text: string, { mostRead, mostSigns }: Most): string | null {
  const signs = [...text];
  // Of a longer one the last word is left out: cut through, a key would not look like one.
  const begun = signs.length > mostRead ? signs.slice(0, mostRead).join("").replace(/[^ ]*$/u, "") : text;
  const clean = begun.replace(strange, keeping(" ")).replace(looseMark, " ").replace(looseApostrophe, " ");
  const plain = wordsOf(clean).map((word) => (isHidden(word) ? "…" : word)).join(" ");
  const whole = plain.replace(/\.{2,}/gu, "…").replace(dot, keeping(" ")).replace(number, keeping("…")).replace(/…(?: *…)+/gu, "…");
  const short = cut(wordsOf(whole), mostSigns);
  return /\p{L}/u.test(short) ? short : null;
}

/** How many signs are read, and how many stay. */
interface Most {
  mostRead: number;
  mostSigns: number;
}

export const sessionName = (name: string): string | null => plainWords(name, { mostRead: 200, mostSigns: 40 });
export const askedQuestion = (question: string): string | null => plainWords(question, { mostRead: 600, mostSigns: 200 });

const longestWord = 24;

/** What the brackets of a pattern have found stays as it is, and all else that fits it becomes `filler`. */
const keeping = (filler: string) => (_: string, kept?: string): string => kept ?? filler;

/** All but letters, marks, digits, spaces and a few signs; of those too what encloses others or is not seen. The colon of a time such as 10:30 is kept. */
const strange = /((?<![\p{L}\p{M}\p{Nd}.:])(?:[01]?[0-9]|2[0-3]):[0-5][0-9](?![\p{L}\p{M}\p{Nd}:]|\.[\p{L}\p{M}\p{Nd}]))|[^\p{L}\p{M}\p{Nd} .,;!?'’()\-–—&%+…]|[\p{Me}\p{DI}]/gu;
/** One that stands on nothing, or is more than the fourth on a letter. Burmese needs four. */
const looseMark = /(?<![\p{L}\p{Nd}]\p{M}{0,3})\p{M}/gu;
/** One that is not inside of a word: it would be a quote. */
const looseApostrophe = /(?<!\p{L}\p{M}{0,4})['’]|['’](?!\p{L})/gu;
/**
 * Kept in a short number of a version, of which an address has more parts, in two or three single letters such as "e.g.", for no domain ends with one
 * letter, and at the end of a word.
 */
const dot = /((?<![\p{L}\p{M}\p{Nd}.])[vV]?[0-9]{1,2}\.[0-9]{1,2}(?:\.[0-9]{1,3})?(?![\p{L}\p{M}\p{Nd}]|\.[\p{L}\p{M}\p{Nd}])|(?<![\p{L}\p{M}\p{Nd}.-])[\p{Script=Latin}\p{Script=Cyrillic}](?:\.[\p{Script=Latin}\p{Script=Cyrillic}]){1,2}(?:\.(?=[ )]|$)|(?=…))|(?<=[\p{L}\p{M}\p{Nd})])\.(?=[ )]|$))|\./gu;
/** Five digits, or seven with no more between them than a telephone number has, or a time. Two years such as 2026-2027 are kept, if they stand alone. */
const number = /((?<![\p{L}\p{M}\p{Nd}.:\-–—]|\+[ (]{0,4})(?:19|20)[0-9]{2}[\-–—](?:19|20)[0-9]{2}(?![\p{L}\p{M}]|[ .:()\-–—+\p{M}]*\p{Nd}))|\p{Nd}(?:[ .:()\-–—+\p{M}]*\p{Nd}){6,}|\p{Nd}{5,}/gu;

const count = (text: string): number => [...text].length;
const wordsOf = (text: string): string[] => text.split(" ").filter(Boolean);
/** Words that hyphens join count one by one, but not with a digit among them, as in a key. */
const partsOf = (word: string): string[] => (/\p{Nd}/u.test(word) ? [word] : word.split("-"));

/** Too long for a word, or like a key: letters and digits by turns. "k8s" and "mp4box" are none, as in `projectName`. */
function isHidden(word: string): boolean {
  return partsOf(word).some((part) => count(part.replaceAll("…", "")) > longestWord) || (word.match(/[\p{L}\p{M}\p{Nd}]+/gu) ?? []).some((part) => {
    const runs = part.match(/\p{Nd}+|[^\p{Nd}]+/gu)!.length;
    return runs > 3 || (runs === 3 && count(part) > 12);
  });
}

/** At the end of a word or at a hyphen, so never inside of a sign that is made of several. */
function cut(words: string[], mostSigns: number): string {
  const whole = words.join(" ");
  if (count(whole) <= mostSigns) return whole;
  let short = "";
  for (const [join, part] of words.flatMap((word, place) => partsOf(word).map((part, of) => [of > 0 ? "-" : place > 0 ? " " : "", part]))) {
    const longer = short + join + part;
    if (count(longer) >= mostSigns) break;
    short = longer;
  }
  return short.replace(/[ .,;!?(\-–—&%+…]+$/u, "") + "…";
}

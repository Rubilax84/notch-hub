/**
 * The name of a project if it may stand in a message: one to three plain words, or null.
 *
 * The same rule as `SpokenName` in Sources/SpokenWords/SpokenName.swift, and at most 4 digits altogether, for a phone may make a number of more.
 * Both are held to test/names.json. What passes is letters, digits and spaces alone, so no link, mention, command or markup can come of it.
 */
export function projectName(name: string): string | null {
  if (name.length > 64 || !/^[A-Za-z0-9\-_. ]+$/.test(name)) return null;
  const words = name.split(/[-_. ]/).filter(Boolean).flatMap(parts);
  const joined = words.join("");
  if (words.length > 3 || joined.length > 24) return null;
  if (!/[A-Za-z]/.test(joined) || joined.replace(/[^0-9]/g, "").length > 4) return null;
  if (!words.every(isPlain) || words.some(isOrder) || isOrder(joined)) return null;
  return words.join(" ");
}

/** "shopAPITests" is "shop", "API" and "Tests". */
const parts = (word: string): string[] => word.split(/(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])/);

/** "k8s", "mp4box" and "2027" are, and "9f86d0" and "AKIA2EXAMPLE7KEY" are not. A number alone has 4 digits at most already. */
function isPlain(word: string): boolean {
  const runs = [...word.matchAll(/[0-9]+|[A-Za-z]+/g)].length;
  return runs <= 2 || (runs === 3 && word.length <= 12);
}

/** Words that tell somebody to do something, or that answer. */
const orders = [
  "allow", "approve", "accept", "confirm", "agree", "permit", "grant", "trust", "deny", "reject", "refuse", "cancel", "ignore",
  "press", "click", "tap", "enter", "type", "run", "running", "say", "answer", "delete", "remove", "yes", "yeah", "yep", "no", "nope", "ok", "okay", "sure",
  "proceed", "continue", "authorize", "authorise", "goahead", "doit", "password", "passcode", "passphrase", "siri", "alexa",
];
/** What may stand around them in a word that was written in one. */
const fillers = ["it", "this", "that", "all", "now", "the", "to", "me", "you", "please", "and", "your"];

/** Made of orders and fillers alone, with at least one order: "allow", "allowed", "pleaseallowit". */
const order = new RegExp(`^(?:${fillers.join("|")})*(?:${orders.join("|")})(?:${[...orders, ...fillers].join("|")})*(?:s|es|d|ed|ing)?$`, "i");
const isOrder = (word: string): boolean => order.test(word);

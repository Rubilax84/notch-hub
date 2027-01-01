/** `bytes` random bytes as base64url, which is all that a link to Telegram may hold. */
export function randomWord(bytes: number): string {
  const word = btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(bytes))));
  return word.replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

/** What is kept of a secret or a code. Both are random and long, so no salt is needed. */
export async function hash(word: string): Promise<Uint8Array> {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(word)));
}

/** Takes as long for a word that is nearly right as for any other. */
export async function isSame(one: string, other: string): Promise<boolean> {
  const [a, b] = await Promise.all([hash(one), hash(other)]);
  return a.reduce((difference, byte, place) => difference | (byte ^ b[place]!), 0) === 0;
}

/** The secret of a Mac from the request, or null where there is none of the right form. */
export const bearer = (request: Request): string | null => /^Bearer ([A-Za-z0-9_-]{43})$/.exec(request.headers.get("authorization") ?? "")?.[1] ?? null;

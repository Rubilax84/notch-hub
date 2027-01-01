import { bare, json } from "./answers.ts";
import { readBody } from "./body.ts";
import type { KnownLinks, NewLinks } from "./links.ts";
import type { NewLinkLimit } from "./newLinkLimit.ts";
import { bearer, hash, randomWord } from "./secrets.ts";

/** POST /phone/link: a secret for the Mac, and a code for the chat. Only here are both seen in plain. */
export async function makeLink(request: Request, links: NewLinks, limit: NewLinkLimit, bot: string, now: number): Promise<Response> {
  if (!(await limit.allows(request))) return bare(429);
  if ((await readBody(request, 0)) === null) return bare(400);
  const secret = randomWord(32), code = randomWord(16);
  if (!(await links.add(await hash(secret), await hash(code), now))) return bare(429);
  return json({ secret, url: `https://t.me/${bot}?start=${code}` });
}

/** GET /phone/link */
export async function showLink(request: Request, links: KnownLinks): Promise<Response> {
  const secret = bearer(request);
  const state = secret && (await links.state(await hash(secret)));
  if (!state) return bare(401);
  return json(state.isConnected ? { state: "connected", name: state.name ?? undefined } : { state: "waiting" });
}

/** DELETE /phone/link: 204 also when there was none. */
export async function removeLink(request: Request, links: KnownLinks): Promise<Response> {
  const secret = bearer(request);
  if (secret) await links.remove(await hash(secret));
  return bare(204);
}

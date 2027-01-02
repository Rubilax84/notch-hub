import { bare, json } from "./answers.ts";
import { readBody } from "./body.ts";
import { readEvent } from "./event.ts";
import { limits } from "./limits.ts";
import type { KnownLinks, Sending } from "./links.ts";
import { pictureOf } from "./picture.ts";
import { bearer, hash } from "./secrets.ts";
import { wordsOf } from "./sentence.ts";
import type { Delivery, Telegram } from "./telegram.ts";
import type { Time } from "./time.ts";

/** POST /phone/event: one notice of ours to the chat of this Mac. */
export async function sendEvent(request: Request, links: KnownLinks & Sending, telegram: Telegram, time: Time): Promise<Response> {
  const body = await readBody(request, limits.eventBytes);
  const event = body && readEvent(body);
  if (!event) return bare(400);
  const word = bearer(request);
  if (!word) return bare(401);
  const secret = await hash(word);

  const counted = await links.count(secret, time.now());
  if (counted === "unknown") return bare(401);
  if (typeof counted === "string") return json({ why: counted }, 429);

  const notice = { ...wordsOf(event, counted.isLastToday), picture: pictureOf(event) };
  let delivery = await telegram.send(counted.chat, notice);
  if (delivery.is === "later" && delivery.seconds <= limits.longestWait) {
    // Everybody whom Telegram has sent away at one moment would be back at one moment.
    await time.wait(delivery.seconds + time.some(Math.min(limits.spread, limits.longestWait - delivery.seconds)));
    if (!(await links.state(secret))) return bare(401); // stopped or disconnected meanwhile
    delivery = await telegram.send(counted.chat, notice);
  }
  if (delivery.is === "blocked") await links.remove(secret);
  return bare(statuses[delivery.is]);
}

const statuses: Record<Delivery["is"], number> = { sent: 200, blocked: 410, later: 502, failed: 502 };

import { BotTelegram } from "./botTelegram.ts";
import { D1Links } from "./d1Links.ts";
import type { Database } from "./d1Links.ts";
import { AddressLimit } from "./newLinkLimit.ts";
import type { RateLimit } from "./newLinkLimit.ts";
import { answer } from "./relay.ts";
import type { Time } from "./time.ts";

/** What wrangler.jsonc and the two secrets give. */
export interface Env {
  DB: Database;
  BOT_NAME: string;
  BOT_TOKEN: string;
  WEBHOOK_SECRET?: string;
  NEW_LINKS?: RateLimit;
}

const time: Time = {
  now: () => Math.floor(Date.now() / 1000),
  wait: (seconds) => new Promise((done) => setTimeout(done, seconds * 1000)),
  some: (most) => Math.random() * most,
};

export default {
  fetch(request: Request, env: Env): Promise<Response> {
    return answer(request, {
      links: new D1Links(env.DB),
      telegram: new BotTelegram(env.BOT_TOKEN, new URL("/phone/picture/", request.url)),
      newLinks: new AddressLimit(env.NEW_LINKS),
      time,
      bot: env.BOT_NAME,
      webhookSecret: env.WEBHOOK_SECRET,
    });
  },

  scheduled(_event: unknown, env: Env): Promise<void> {
    return new D1Links(env.DB).clean(time.now());
  },
};

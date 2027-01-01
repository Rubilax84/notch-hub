import { bare } from "./answers.ts";
import { hearChat } from "./chatRoute.ts";
import { sendEvent } from "./eventRoute.ts";
import { makeLink, removeLink, showLink } from "./linkRoutes.ts";
import type { LinkStore } from "./links.ts";
import type { NewLinkLimit } from "./newLinkLimit.ts";
import type { Telegram } from "./telegram.ts";
import type { Time } from "./time.ts";

export interface Parts {
  links: LinkStore;
  telegram: Telegram;
  newLinks: NewLinkLimit;
  time: Time;
  bot: string;
  webhookSecret: string | undefined;
}

/** Who answers what. Whatever throws on the way is the store: 503, and not a word of why. */
export async function answer(request: Request, { links, telegram, newLinks, time, bot, webhookSecret }: Parts): Promise<Response> {
  try {
    const { protocol, pathname } = new URL(request.url);
    if (protocol !== "https:") return bare(404); // so that nobody gets used to a line on which a secret can be read
    switch (`${request.method} ${pathname}`) {
      case "POST /phone/link": return await makeLink(request, links, newLinks, bot, time.now());
      case "GET /phone/link": return await showLink(request, links);
      case "DELETE /phone/link": return await removeLink(request, links);
      case "POST /phone/event": return await sendEvent(request, links, telegram, time);
      case "POST /phone/telegram": return await hearChat(request, links, webhookSecret, time.now());
      default: return bare(404);
    }
  } catch {
    return bare(503);
  }
}

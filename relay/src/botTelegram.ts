import { parse } from "./json.ts";
import type { Delivery, Notice, Telegram } from "./telegram.ts";

/** Telegram's Bot API. The token is a part of the address, so no address and no error from here may be shown or kept. */
export class BotTelegram implements Telegram {
  readonly #token: string;
  readonly #pictures: URL;
  readonly #fetch: typeof fetch;
  readonly #patience: number;

  /**
   * `pictures`: the folder from which Telegram takes them, each once. `patience` in ms, for all that one notice asks: two tries and the longest
   * wait between them fit in the 45 s of the hub.
   */
  constructor(token: string, pictures: URL, ask: typeof fetch = (...request) => fetch(...request), patience = 7_000) {
    this.#token = token;
    this.#pictures = pictures;
    this.#fetch = ask;
    this.#patience = patience;
  }

  async send(chat: number, notice: Notice): Promise<Delivery> {
    const text = [notice.title, ...notice.lines].join("\n"), entities = [{ type: "bold", offset: 0, length: notice.title.length }];
    const signal = AbortSignal.timeout(this.#patience);
    try {
      const photo = new URL(`${notice.picture}.jpg`, this.#pictures).href;
      const shown = await this.#ask("sendPhoto", { chat_id: chat, photo, caption: text, caption_entities: entities }, signal);
      if (shown.status !== 400) return await delivery(shown);
      // Nothing was sent: it could not get the picture, or the chat takes none. The words matter more.
      shown.body?.cancel().catch(() => {});
      return await delivery(await this.#ask("sendMessage", { chat_id: chat, text, entities, link_preview_options: { is_disabled: true } }, signal));
    } catch {
      return { is: "failed" };
    }
  }

  #ask(method: string, body: object, signal: AbortSignal): Promise<Response> {
    return this.#fetch(`https://api.telegram.org/bot${this.#token}/${method}`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body),
      redirect: "manual",
      signal,
    });
  }
}

async function delivery(answer: Response): Promise<Delivery> {
  if (answer.status !== 429) {
    answer.body?.cancel().catch(() => {}); // what it says is of no use, and a failure while reading would make "failed" of "sent"
    return { is: answer.status === 200 ? "sent" : answer.status === 403 ? "blocked" : "failed" };
  }
  const body = parse(new Uint8Array(await answer.arrayBuffer())) as { parameters?: { retry_after?: unknown } } | null;
  const seconds = body?.parameters?.retry_after;
  return typeof seconds === "number" ? { is: "later", seconds } : { is: "failed" };
}

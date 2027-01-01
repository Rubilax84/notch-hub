import { parse } from "./json.ts";
import { message } from "./telegram.ts";
import type { Delivery, Telegram } from "./telegram.ts";

/** Telegram's Bot API. The token is a part of the address, so no address and no error from here may be shown or kept. */
export class BotTelegram implements Telegram {
  readonly #token: string;
  readonly #fetch: typeof fetch;
  readonly #patience: number;

  /** `patience` in ms: two tries and the longest wait between them fit in the 45 s of the hub. */
  constructor(token: string, ask: typeof fetch = (...request) => fetch(...request), patience = 7_000) {
    this.#token = token;
    this.#fetch = ask;
    this.#patience = patience;
  }

  async send(chat: number, text: string): Promise<Delivery> {
    try {
      const answer = await this.#fetch(`https://api.telegram.org/bot${this.#token}/sendMessage`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(message(chat, text)),
        redirect: "manual",
        signal: AbortSignal.timeout(this.#patience),
      });
      return await delivery(answer);
    } catch {
      return { is: "failed" };
    }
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

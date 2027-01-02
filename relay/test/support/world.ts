import { D1Links } from "../../src/d1Links.ts";
import { AddressLimit } from "../../src/newLinkLimit.ts";
import type { RateLimit } from "../../src/newLinkLimit.ts";
import { answer } from "../../src/relay.ts";
import type { Delivery, Notice, Telegram } from "../../src/telegram.ts";
import { FakeD1 } from "./database.ts";

/** Noon, so that no test crosses midnight without meaning to. */
export const noon = 20_000 * 86_400 + 43_200;
export const webhookSecret = "invented-webhook-secret";

/** Takes every message, unless other deliveries are laid out for the next ones. */
export class FakeTelegram implements Telegram {
  sent: { chat: number; text: string; picture: string }[] = [];
  next: Delivery[] = [];

  async send(chat: number, { title, lines, picture }: Notice): Promise<Delivery> {
    this.sent.push({ chat, text: [title, ...lines].join("\n"), picture });
    return this.next.shift() ?? { is: "sent" };
  }
}

export interface Link {
  secret: string;
  code: string;
}

/** The whole relay with a made-up Telegram, clock and D1. */
export class World {
  readonly d1 = new FakeD1();
  readonly telegram = new FakeTelegram();
  now = noon;
  waited: number[] = [];
  /** Which part of what it may be a made-up chance is. */
  chance = 0;
  /** What happens while the relay waits. */
  meanwhile: () => Promise<unknown> = async () => {};
  limit: RateLimit | undefined;
  webhookSecret: string | undefined = webhookSecret;

  ask(method: string, path: string, { secret, body, headers = {}, protocol = "https" }: { secret?: string; body?: BodyInit; headers?: Record<string, string>; protocol?: string } = {}): Promise<Response> {
    if (secret !== undefined) headers = { ...headers, authorization: `Bearer ${secret}` };
    const request = new Request(`${protocol}://phone.example.com${path}`, { method, headers, body, duplex: "half" } as RequestInit);
    return answer(request, {
      links: new D1Links(this.d1),
      telegram: this.telegram,
      newLinks: new AddressLimit(this.limit),
      time: {
        now: () => this.now,
        wait: async (seconds) => {
          this.waited.push(seconds);
          await this.meanwhile();
        },
        some: (most) => this.chance * most,
      },
      bot: "invented_bot",
      webhookSecret: this.webhookSecret,
    });
  }

  event(secret: string | undefined, event: object = { v: 1, kind: "waits", agent: "claude" }): Promise<Response> {
    return this.ask("POST", "/phone/event", { secret, body: JSON.stringify(event) });
  }

  async newLink(): Promise<Link> {
    const made = (await (await this.ask("POST", "/phone/link")).json()) as { secret: string; url: string };
    return { secret: made.secret, code: made.url.split("start=")[1]! };
  }

  /** An update as Telegram sends it. */
  update(update: unknown, secret: string | null = webhookSecret): Promise<Response> {
    const headers: Record<string, string> = secret === null ? {} : { "x-telegram-bot-api-secret-token": secret };
    return this.ask("POST", "/phone/telegram", { headers, body: typeof update === "string" ? update : JSON.stringify(update) });
  }

  write(chat: number, text: string, firstName: string | undefined = "Anna"): Promise<Response> {
    return this.update({ update_id: 1, message: { message_id: 1, from: { id: chat }, chat: { id: chat, type: "private", first_name: firstName }, text } });
  }

  /** What the bot replies, or null. */
  async reply(chat: number, text: string, firstName?: string): Promise<string | null> {
    const body = await (await this.write(chat, text, firstName)).text();
    return body === "" ? null : (JSON.parse(body) as { text: string }).text;
  }

  async linked(chat = 7): Promise<Link> {
    const link = await this.newLink();
    await this.write(chat, `/start ${link.code}`);
    return link;
  }
}

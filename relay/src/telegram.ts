import type { Picture } from "./picture.ts";

/** What is said: one line that stands out, and those below it. */
export interface Words {
  title: string;
  lines: string[];
}

export interface Notice extends Words {
  picture: Picture;
}

/** Whoever brings a notice to a chat. It never throws. */
export interface Telegram {
  send(chat: number, notice: Notice): Promise<Delivery>;
}

/** `blocked`: the chat does not want the bot, or is gone. `later`: not sent, and may be tried again after so many seconds. */
export type Delivery = { is: "sent" } | { is: "blocked" } | { is: "later"; seconds: number } | { is: "failed" };

/** A reply as Telegram wants it: plain text, and no preview of anything. */
export const message = (chat: number, text: string) => ({ chat_id: chat, text, link_preview_options: { is_disabled: true } });

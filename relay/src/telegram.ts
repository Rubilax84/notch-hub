/** Whoever brings a text to a chat. It never throws. */
export interface Telegram {
  send(chat: number, text: string): Promise<Delivery>;
}

/** `blocked`: the chat does not want the bot, or is gone. `later`: not sent, and may be tried again after so many seconds. */
export type Delivery = { is: "sent" } | { is: "blocked" } | { is: "later"; seconds: number } | { is: "failed" };

/** A message as Telegram wants it: plain text, and no preview of anything. */
export const message = (chat: number, text: string) => ({ chat_id: chat, text, link_preview_options: { is_disabled: true } });

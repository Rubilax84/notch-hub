import { bare, json } from "./answers.ts";
import { readBody } from "./body.ts";
import { parse } from "./json.ts";
import { limits } from "./limits.ts";
import type { Chats } from "./links.ts";
import { hash, isSame } from "./secrets.ts";
import { replies } from "./sentence.ts";
import { message } from "./telegram.ts";

/**
 * POST /phone/telegram: what somebody wrote to the bot. Always 200, or Telegram would bring the same again and again.
 * Without a secret of our own nobody is believed.
 */
export async function hearChat(request: Request, links: Chats, ownSecret: string | undefined, now: number): Promise<Response> {
  try {
    const given = request.headers.get("x-telegram-bot-api-secret-token");
    if (!ownSecret || !given || !(await isSame(given, ownSecret))) return bare(200);
    const body = await readBody(request, limits.webhookBytes);
    const said = body && readMessage(body);
    if (!said) return bare(200);
    return json({ method: "sendMessage", ...message(said.chat, await reply(said, links, now)) });
  } catch {
    return bare(200); // the store failed: no reply tells that nothing was done
  }
}

interface Said {
  chat: number;
  text: string;
  name: string | null;
}

/** A text in a private chat, or null for everything else that Telegram may send. */
function readMessage(body: Uint8Array): Said | null {
  const message = (parse(body) as { message?: { chat?: Record<string, unknown>; text?: unknown } } | null)?.message;
  const chat = message?.chat;
  if (chat?.type !== "private" || !Number.isSafeInteger(chat.id) || typeof message?.text !== "string") return null;
  const name = typeof chat.first_name === "string" ? [...chat.first_name].slice(0, limits.nameLength).join("") : null;
  return { chat: chat.id as number, text: message.text, name };
}

async function reply({ chat, text, name }: Said, links: Chats, now: number): Promise<string> {
  if (text === "/stop") {
    await links.stop(chat);
    return replies.stopped;
  }
  const code = /^\/start ([A-Za-z0-9_-]{22})$/.exec(text)?.[1];
  if (!code) return replies.help;
  return (await links.take(await hash(code), chat, name, now)) ? replies.connected : replies.refused;
}

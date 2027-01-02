import assert from "node:assert/strict";
import { test } from "node:test";
import { BotTelegram } from "../src/botTelegram.ts";
import type { Delivery, Notice } from "../src/telegram.ts";

const token = "123456:invented-token";
const pictures = new URL("https://phone.example.com/phone/picture/");
const notice: Notice = { title: "Claude has a question", lines: ["shop 🚀", "And 2 more agents."], picture: "question" };
const words = "Claude has a question\nshop 🚀\nAnd 2 more agents.", bold = [{ type: "bold", offset: 0, length: 21 }];
const bot = (...answers: (() => Response | Promise<Response>)[]) => new BotTelegram(token, pictures, (async () => (answers.length > 1 ? answers.shift()! : answers[0]!)()) as typeof fetch);

/** What is asked of Telegram while it answers so. */
async function asked(...statuses: number[]): Promise<{ is: Delivery["is"]; calls: [string, RequestInit][] }> {
  const calls: [string, RequestInit][] = [];
  const telegram = new BotTelegram(token, pictures, (async (url: string, request: RequestInit) => (calls.push([url, request]), new Response("{}", { status: statuses.shift() }))) as typeof fetch);
  return { is: (await telegram.send(7, notice)).is, calls };
}
const body = ([, request]: [string, RequestInit]) => JSON.parse(request.body as string);

test("a notice is a picture with plain words, the first line bold, and no redirect is followed", async () => {
  const { is, calls } = await asked(200);
  assert.deepEqual([is, calls.length], ["sent", 1]);
  const [url, request] = calls[0]!;
  assert.equal(url, `https://api.telegram.org/bot${token}/sendPhoto`);
  assert.deepEqual([request.method, request.redirect, request.headers], ["POST", "manual", { "content-type": "application/json" }]);
  assert.deepEqual(body(calls[0]!), { chat_id: 7, photo: "https://phone.example.com/phone/picture/question.jpg", caption: words, caption_entities: bold });
});

test("without its picture the words are sent, and only where nothing was sent before", async () => {
  const { is, calls } = await asked(400, 200);
  assert.deepEqual([is, calls.length], ["sent", 2]);
  assert.equal(calls[1]![0], `https://api.telegram.org/bot${token}/sendMessage`);
  assert.deepEqual(body(calls[1]!), { chat_id: 7, text: words, entities: bold, link_preview_options: { is_disabled: true } });
  assert.equal(calls[0]![1].signal, calls[1]![1].signal, "both in the time of one");
  for (const [status, is] of [[403, "blocked"], [429, "failed"], [500, "failed"], [404, "failed"]] as const) {
    assert.deepEqual([(await asked(400, status)).is, (await asked(status)).calls.length], [is, 1]);
  }
  assert.equal((await asked(400, 400)).calls.length, 2);
});

test("what Telegram answers", async () => {
  const late = (parameters: unknown) => () => Response.json({ ok: false, error_code: 429, parameters }, { status: 429 });
  assert.deepEqual(await bot(() => new Response("{}", { status: 403 })).send(7, notice), { is: "blocked" });
  assert.deepEqual(await bot(late({ retry_after: 5 })).send(7, notice), { is: "later", seconds: 5 });
  for (const odd of [undefined, {}, { retry_after: "5" }, { retry_after: null }]) assert.deepEqual(await bot(late(odd)).send(7, notice), { is: "failed" });
  for (const body of ["", "null", "<html>"]) assert.deepEqual(await bot(() => new Response(body, { status: 429 })).send(7, notice), { is: "failed" });
  for (const status of [302, 400, 401, 404, 500, 502]) assert.deepEqual(await bot(() => new Response(null, { status })).send(7, notice), { is: "failed" });
});

test("a body that breaks off does not make a sent message a failed one", async () => {
  const broken = () => new ReadableStream({ pull: (to) => to.error(new Error("made up")), cancel: () => Promise.reject(new Error("made up")) });
  assert.deepEqual(await bot(() => new Response(broken())).send(7, notice), { is: "sent" });
  assert.deepEqual(await bot(() => new Response(broken(), { status: 429 })).send(7, notice), { is: "failed" });
});

test("no network and no answer in time are failures, never an error with the address in it", async () => {
  assert.deepEqual(await bot(() => Promise.reject(new Error(`no way to bot${token}`))).send(7, notice), { is: "failed" });
  const silent = ((_: string, { signal }: RequestInit) => new Promise((_done, fail) => signal?.addEventListener("abort", () => fail(signal.reason)))) as typeof fetch;
  const alive = setTimeout(() => {}, 5_000); // the clock of a signal alone does not keep Node running
  assert.deepEqual(await new BotTelegram(token, pictures, silent, 20).send(7, notice), { is: "failed" });
  clearTimeout(alive);
});

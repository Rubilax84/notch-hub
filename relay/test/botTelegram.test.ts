import assert from "node:assert/strict";
import { test } from "node:test";
import { BotTelegram } from "../src/botTelegram.ts";

const token = "123456:invented-token";
const bot = (answer: () => Response | Promise<Response>) => new BotTelegram(token, (async () => answer()) as typeof fetch);

test("a message is asked for as plain text without a preview, and no redirect is followed", async () => {
  const asked: [string, RequestInit][] = [];
  const telegram = new BotTelegram(token, (async (url: string, request: RequestInit) => (asked.push([url, request]), new Response("{}"))) as typeof fetch);
  assert.deepEqual(await telegram.send(7, "Hello."), { is: "sent" });
  const [url, request] = asked[0]!;
  assert.equal(url, `https://api.telegram.org/bot${token}/sendMessage`);
  assert.deepEqual([request.method, request.redirect, request.headers], ["POST", "manual", { "content-type": "application/json" }]);
  assert.deepEqual(JSON.parse(request.body as string), { chat_id: 7, text: "Hello.", link_preview_options: { is_disabled: true } });
  assert.equal(asked.length, 1);
});

test("what Telegram answers", async () => {
  const late = (parameters: unknown) => () => Response.json({ ok: false, error_code: 429, parameters }, { status: 429 });
  assert.deepEqual(await bot(() => new Response("{}", { status: 403 })).send(7, ""), { is: "blocked" });
  assert.deepEqual(await bot(late({ retry_after: 5 })).send(7, ""), { is: "later", seconds: 5 });
  for (const odd of [undefined, {}, { retry_after: "5" }, { retry_after: null }]) assert.deepEqual(await bot(late(odd)).send(7, ""), { is: "failed" });
  for (const body of ["", "null", "<html>"]) assert.deepEqual(await bot(() => new Response(body, { status: 429 })).send(7, ""), { is: "failed" });
  for (const status of [302, 400, 401, 404, 500, 502]) assert.deepEqual(await bot(() => new Response(null, { status })).send(7, ""), { is: "failed" });
});

test("a body that breaks off does not make a sent message a failed one", async () => {
  const broken = () => new ReadableStream({ pull: (to) => to.error(new Error("made up")), cancel: () => Promise.reject(new Error("made up")) });
  assert.deepEqual(await bot(() => new Response(broken())).send(7, ""), { is: "sent" });
  assert.deepEqual(await bot(() => new Response(broken(), { status: 429 })).send(7, ""), { is: "failed" });
});

test("no network and no answer in time are failures, never an error with the address in it", async () => {
  assert.deepEqual(await bot(() => Promise.reject(new Error(`no way to bot${token}`))).send(7, ""), { is: "failed" });
  const silent = ((_: string, { signal }: RequestInit) => new Promise((_done, fail) => signal?.addEventListener("abort", () => fail(signal.reason)))) as typeof fetch;
  const alive = setTimeout(() => {}, 5_000); // the clock of a signal alone does not keep Node running
  assert.deepEqual(await new BotTelegram(token, silent, 20).send(7, ""), { is: "failed" });
  clearTimeout(alive);
});

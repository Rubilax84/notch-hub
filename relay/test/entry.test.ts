import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import relay from "../src/index.ts";
import type { Env } from "../src/index.ts";
import { FakeD1 } from "./support/database.ts";

const token = "123456:invented-token", webhookSecret = "invented-webhook-secret";

/** The whole entry as Cloudflare calls it; only `fetch` and D1 are made up. */
async function inWorld(act: (env: Env & { DB: FakeD1 }, answers: Response[], sent: string[]) => Promise<void>): Promise<void> {
  const real = globalThis.fetch, answers: Response[] = [], sent: string[] = [];
  globalThis.fetch = (async (_url: string, request: RequestInit) => (sent.push(String(request.body)), answers.shift() ?? new Response("{}"))) as typeof fetch;
  try {
    await act({ DB: new FakeD1(), BOT_NAME: "invented_bot", BOT_TOKEN: token, WEBHOOK_SECRET: webhookSecret }, answers, sent);
  } finally {
    globalThis.fetch = real;
  }
}

const post = (path: string, headers: Record<string, string>, body?: object) =>
  new Request(`https://phone.example.com${path}`, { method: "POST", headers, body: body && JSON.stringify(body) });

/** From a new link to a message, with every answer as text. */
async function wholeWay(env: Env, names: { project?: string; chat?: string } = {}): Promise<{ secret: string; code: string; answers: string[] }> {
  const made = await (await relay.fetch(post("/phone/link", {}), env)).json() as { secret: string; url: string };
  const code = made.url.split("start=")[1]!, answers: string[] = [];
  const headers = { "x-telegram-bot-api-secret-token": webhookSecret };
  const chat = { id: 70_707, type: "private", first_name: "Anna" };
  const mac = { authorization: `Bearer ${made.secret}` };
  for (const request of [
    post("/phone/telegram", headers, { message: { chat, text: `/start ${code}` } }),
    post("/phone/event", mac, { v: 1, kind: "waits", agent: "claude", ...names }),
    post("/phone/event", mac, { v: 1, kind: "waits", agent: "claude", ...names }),
    post("/phone/event", mac, { v: 1, kind: "waits", agent: "claude", ...names, text: "hi" }),
    post("/phone/telegram", headers, { message: { chat, text: "words of a stranger" } }),
  ]) {
    const answer = await relay.fetch(request, env);
    answers.push(`${answer.status} ${JSON.stringify([...answer.headers])} ${await answer.text()}`);
  }
  return { secret: made.secret, code, answers };
}

test("the entry puts the parts together, with and without the limit of addresses", () => inWorld(async (env) => {
  const { answers } = await wholeWay(env);
  assert.deepEqual(answers.map((answer) => answer.slice(0, 3)), ["200", "200", "429", "400", "200"]);
  env.NEW_LINKS = { limit: async () => ({ success: false }) };
  assert.equal((await relay.fetch(post("/phone/link", {}), env)).status, 429);
}));

test("the pictures are asked for where the relay itself is", () => inWorld(async (env, _answers, sent) => {
  await wholeWay(env);
  assert.deepEqual(sent.map((body) => JSON.parse(body).photo), ["https://phone.example.com/phone/picture/waiting.jpg"]);
}));

test("the entry really waits as long as Telegram says, and a part of 10 s more", (run) => inWorld(async (env, answers) => {
  run.mock.method(Math, "random", () => 0.005);
  const { secret } = await wholeWay(env);
  env.DB.sqlite.exec("UPDATE links SET last = 0");
  answers.push(Response.json({ parameters: { retry_after: 0.05 } }, { status: 429 }));
  const began = performance.now();
  const answer = await relay.fetch(post("/phone/event", { authorization: `Bearer ${secret}` }, { v: 1, kind: "test", agent: "claude" }), env);
  assert.equal(answer.status, 200);
  assert.ok(performance.now() - began >= 95);
}));

test("the hourly call cleans", () => inWorld(async (env) => {
  await relay.fetch(post("/phone/link", {}), env);
  env.DB.sqlite.exec("UPDATE links SET made = made - 901");
  await relay.scheduled({}, env);
  assert.equal(env.DB.rows("links").length, 0);
}));

test("nothing is logged, and no answer holds a secret, a code, a name or what somebody wrote", () => inWorld(async (env) => {
  const logged: unknown[] = [];
  const methods = ["log", "info", "warn", "error", "debug", "trace"] as const;
  const real = methods.map((method) => console[method]);
  for (const method of methods) console[method] = (...words: unknown[]) => void logged.push(words);
  try {
    const { secret, code, answers } = await wholeWay(env, { project: "shop-api", chat: "Checkout tests" });
    env.DB.failsAfter = 0;
    answers.push(...(await Promise.all([post("/phone/link", {}), post("/phone/event", { authorization: `Bearer ${secret}` }, { v: 1, kind: "test", agent: "codex" })].map(async (request) => (await relay.fetch(request, env)).text()))));
    for (const word of [secret, code, token, webhookSecret, "Anna", "stranger", "shop", "Checkout", "D1_ERROR"]) assert.ok(!answers.join("\n").includes(word), word);
    // The chat stands only in the reply to Telegram, which has to know where to.
    assert.deepEqual(answers.map((answer) => answer.includes("70707")), [true, false, false, false, true, false, false]);
    const kept = JSON.stringify(env.DB.rows("links"));
    for (const word of [secret, code, "shop", "Checkout", "stranger"]) assert.ok(!kept.includes(word), word);
  } finally {
    methods.forEach((method, place) => (console[method] = real[place]!));
  }
  assert.deepEqual(logged, []);
}));

test("the configuration: no logs, no second address, every hour, and no secret in it", () => {
  const text = readFileSync(new URL("../wrangler.jsonc", import.meta.url), "utf8");
  const config = JSON.parse(text.replace(/^\s*\/\/.*$/gm, "").replace(/,\s*\/\/.*$/gm, ","));
  assert.deepEqual([config.observability, config.workers_dev, config.preview_urls], [{ enabled: false }, false, false]);
  assert.deepEqual(config.triggers.crons, ["17 * * * *"]);
  assert.deepEqual([config.d1_databases[0].binding, config.ratelimits[0].name, Object.keys(config.vars)], ["DB", "NEW_LINKS", ["BOT_NAME"]]);
  assert.deepEqual(config.assets, { directory: "public", html_handling: "none", not_found_handling: "none" });
  assert.deepEqual(config.ratelimits[0].simple, { limit: 5, period: 60 });
});

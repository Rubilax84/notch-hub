import assert from "node:assert/strict";
import { test } from "node:test";
import { replies } from "../src/sentence.ts";
import { World } from "./support/world.ts";

test("a code connects the chat, and the reply is a plain message", async () => {
  const world = new World();
  const { secret, code } = await world.newLink();
  const answer = await world.write(7, `/start ${code}`);
  assert.equal(answer.status, 200);
  assert.deepEqual(await answer.json(), { method: "sendMessage", chat_id: 7, text: replies.connected, link_preview_options: { is_disabled: true } });
  assert.equal((await world.event(secret)).status, 200);
  const row = world.d1.rows("links")[0]!;
  assert.deepEqual([row.chat, row.code, row.name], [7, null, "Anna"]);
});

test("a code is taken once: by one of two at once, and never again", async () => {
  const world = new World();
  const { code } = await world.newLink();
  const both = await Promise.all([world.reply(7, `/start ${code}`), world.reply(8, `/start ${code}`)]);
  assert.deepEqual([...both].sort(), [replies.connected, replies.refused]);
  for (const chat of [7, 8, 9]) assert.equal(await world.reply(chat, `/start ${code}`), replies.refused);
  assert.equal(world.d1.rows("links")[0]!.chat, both[0] === replies.connected ? 7 : 8);
});

test("a code lives for 15 minutes", async () => {
  const world = new World();
  const early = await world.newLink(), late = await world.newLink();
  world.now += 899;
  assert.equal(await world.reply(7, `/start ${early.code}`), replies.connected);
  world.now += 1;
  assert.equal(await world.reply(7, `/start ${late.code}`), replies.refused);
});

test("5 Macs for a chat, also when two come at once; another chat is not touched by it", async () => {
  const world = new World();
  for (let mac = 0; mac < 4; mac++) await world.linked(7);
  const two = [await world.newLink(), await world.newLink()];
  const both = await Promise.all(two.map(({ code }) => world.reply(7, `/start ${code}`)));
  assert.deepEqual([...both].sort(), [replies.connected, replies.refused]);
  assert.equal(await world.reply(8, `/start ${two[both.indexOf(replies.refused)]!.code}`), replies.connected);
});

test("/stop deletes all links of the chat and of no other", async () => {
  const world = new World();
  const mine = [await world.linked(7), await world.linked(7)], other = await world.linked(8);
  assert.equal(await world.reply(7, "/stop"), replies.stopped);
  for (const { secret } of mine) assert.equal((await world.event(secret)).status, 401);
  assert.equal((await world.event(other.secret)).status, 200);
  assert.equal(await world.reply(7, "/stop"), replies.stopped);
});

test("everything else that is written gets the help", async () => {
  const world = new World();
  const { code } = await world.newLink();
  for (const text of ["hello", "", "/start", "/start ", `/start ${code}x`, `/start ${code.slice(1)}`, `/start  ${code}`, `x /start ${code}`, `/start ${code}\n`, `/START ${code}`, "/stop now", "/help"]) {
    assert.equal(await world.reply(7, text), replies.help, text);
  }
  assert.equal(await world.reply(7, `/start ${"A".repeat(22)}`), replies.refused, "the form of a code, and nobody made it");
  assert.equal(world.d1.rows("links")[0]!.chat, null);
});

test("only Telegram is believed, and nobody without a secret of our own", async () => {
  const update = (code: string) => ({ message: { chat: { id: 7, type: "private" }, text: `/start ${code}` } });
  for (const [given, own] of [["wrong", "right"], [null, "right"], ["", "right"], ["righ", "right"], ["undefined", undefined], ["", ""], [null, undefined]] as const) {
    const world = new World();
    world.webhookSecret = own;
    const { code } = await world.newLink();
    world.d1.asked = [];
    const answer = await world.update(update(code), given);
    assert.deepEqual([answer.status, await answer.text(), world.d1.asked.length], [200, "", 0]);
  }
});

test("groups, edited messages and odd updates are left without an answer", async () => {
  const world = new World();
  const { code } = await world.linked();
  world.d1.asked = [];
  const text = `/start ${code}`, chat = { id: 7, type: "private" };
  const odd: unknown[] = [
    ...["group", "supergroup", "channel", undefined].map((type) => ({ message: { chat: { id: -5, type }, text: "/stop" } })),
    { edited_message: { chat, text } }, { channel_post: { chat, text } }, { callback_query: { data: text } },
    { message: { chat, photo: [] } }, { message: { chat, text: 5 } }, { message: { text } }, { message: null }, { message: { chat: null, text } },
    { message: { chat: { id: "7", type: "private" }, text } }, { message: { chat: { id: 2 ** 60, type: "private" }, text } }, { message: { chat: { type: "private" }, text } },
    "", "{", "null", "[]", "5",
  ];
  for (const update of odd) {
    const answer = await world.update(update);
    assert.deepEqual([answer.status, await answer.text()], [200, ""], JSON.stringify(update));
  }
  assert.equal(world.d1.asked.length, 0);
});

test("an update of 16 KB is read and a longer one is not, and both are 200", async () => {
  const world = new World();
  const update = JSON.stringify({ message: { chat: { id: 7, type: "private" }, text: "hi" } });
  assert.notEqual(await (await world.update(update.padEnd(16_384))).text(), "");
  const long = await world.update(update.padEnd(16_385));
  assert.deepEqual([long.status, await long.text()], [200, ""]);
});

test("the name is cut at 64 signs, never through one, and may be missing", async () => {
  const world = new World();
  const { code } = await world.newLink();
  await world.write(7, `/start ${code}`, "😀".repeat(65));
  assert.equal(world.d1.rows("links")[0]!.name, "😀".repeat(64));
  const other = await world.newLink();
  await world.update({ message: { chat: { id: 8, type: "private", first_name: 5 }, text: `/start ${other.code}` } });
  assert.deepEqual(await (await world.ask("GET", "/phone/link", { secret: other.secret })).json(), { state: "connected" });
});

import assert from "node:assert/strict";
import { test } from "node:test";
import { noon, World } from "./support/world.ts";

const why = async (answer: Response): Promise<unknown> => [answer.status, await answer.text()];
const event = JSON.stringify({ v: 1, kind: "waits", agent: "claude" });

/** A body that says nothing of its length. */
const stream = (...pieces: string[]): ReadableStream =>
  new ReadableStream({ start: (to) => (pieces.forEach((piece) => to.enqueue(new TextEncoder().encode(piece))), to.close()) });

/** Two that come at once: which of them is first is not said. */
const atOnce = async (...answers: Promise<Response>[]): Promise<unknown> => (await Promise.all((await Promise.all(answers)).map(why))).sort();

test("an event becomes a notice in the chat of its Mac", async () => {
  const world = new World();
  const one = await world.linked(7), other = await world.linked(8);
  const answer = await world.event(one.secret, { v: 1, kind: "waits", agent: "claude", what: "edit", project: "shop-api", more: 2 });
  assert.deepEqual(await why(answer), [200, ""]);
  assert.equal((await world.event(other.secret, { v: 1, kind: "test", agent: "claude" })).status, 200);
  assert.deepEqual(world.telegram.sent, [
    { chat: 7, text: "Claude wants to edit files\nProject: shop api\nAnd 2 more agents.", picture: "waiting" },
    { chat: 8, text: "This is a test from Notch Hub", picture: "test" },
  ]);
});

test("the longest name of a session fits into an event, in any script", async () => {
  const world = new World();
  const { secret } = await world.linked();
  for (const sign of ["я", "試", "\u{10428}"]) {
    const chat = `${sign.repeat(20)} ${sign.repeat(19)}`, body = JSON.stringify({ v: 1, kind: "failed", agent: "antigravity", why: "billing", more: 9, chat });
    assert.ok(new TextEncoder().encode(body).length <= 300);
    assert.equal((await world.ask("POST", "/phone/event", { secret, body })).status, 200);
    assert.equal(world.telegram.sent.at(-1)?.text, `Antigravity has stopped. There is a problem with billing.\nChat: ${chat}\nAnd 9 more agents.`);
    world.now += 10;
  }
});

test("the longest name and the longest question fit into an event together, and into what Telegram takes below a picture", async () => {
  const world = new World();
  const { secret } = await world.linked();
  const sign = "\u{10428}", chat = `${sign.repeat(20)} ${sign.repeat(19)}`, question = `${`${sign.repeat(19)} `.repeat(9)}${sign.repeat(20)}`;
  const body = JSON.stringify({ v: 1, kind: "waits", agent: "antigravity", what: "question", more: 9, rest: "reviews", chat, question });
  assert.ok([...question].length === 200 && new TextEncoder().encode(body).length <= 1100);
  assert.equal((await world.ask("POST", "/phone/event", { secret, body })).status, 200);
  const { text } = world.telegram.sent[0]!;
  assert.equal(text, `Antigravity has a question\nChat: ${chat}\nQuestion: ${question}\nAnd 9 more reviews.`);
  assert.ok(text.length < 1024);
});

test("1,536 bytes are read and 1,537 are not, with and without a length", async () => {
  const world = new World();
  const { secret } = await world.linked();
  const post = (body: BodyInit, headers = {}) => world.ask("POST", "/phone/event", { secret, body, headers });
  assert.equal((await post(event.padEnd(1537))).status, 400);
  assert.equal((await post(stream(event, " ".repeat(1537 - event.length)))).status, 400);
  assert.equal((await post(event, { "content-length": "1537" })).status, 400);
  assert.equal(world.telegram.sent.length, 0);
  assert.equal((await post(event.padEnd(1536))).status, 200);
  world.now += 10;
  assert.equal((await post(stream(event, " ".repeat(1536 - event.length)))).status, 200);
});

test("a stream without an end is left after the piece that is too much", async () => {
  const world = new World();
  let pulled = 0, isCancelled = false;
  const endless = new ReadableStream({ pull: (to) => (pulled++, to.enqueue(new Uint8Array(1024))), cancel: () => void (isCancelled = true) });
  assert.equal((await world.ask("POST", "/phone/event", { body: endless })).status, 400);
  assert.ok(isCancelled && pulled < 8);
});

test("the shape comes before the secret, and the secret before the store", async () => {
  const world = new World();
  const { secret } = await world.linked();
  world.d1.asked = [];
  assert.equal((await world.event(undefined, { v: 1 })).status, 400);
  assert.equal((await world.event(secret, { v: 1, kind: "waits", agent: "claude", text: "hi" })).status, 400);
  assert.equal((await world.ask("POST", "/phone/event", { secret })).status, 400);
  assert.equal((await world.event(undefined)).status, 401);
  assert.equal((await world.event("short")).status, 401);
  assert.equal(world.d1.asked.length, 0);
});

test("an unknown secret and a link that nobody took are not linked", async () => {
  const world = new World();
  const { secret } = await world.newLink();
  assert.deepEqual(await why(await world.event("A".repeat(43))), [401, ""]);
  assert.deepEqual(await why(await world.event(secret)), [401, ""]);
  assert.deepEqual([world.telegram.sent.length, world.d1.rows("days")[0]!.sent, world.d1.rows("links")[0]!.sent], [0, 0, 0]);
});

test("10 s between two, also when two come at once", async () => {
  const world = new World();
  const { secret } = await world.linked();
  assert.deepEqual(await atOnce(world.event(secret), world.event(secret)), [[200, ""], [429, '{"why":"soon"}']]);
  world.now += 9;
  assert.deepEqual(await why(await world.event(secret)), [429, '{"why":"soon"}']);
  world.now += 1;
  assert.equal((await world.event(secret)).status, 200);
  assert.deepEqual([world.telegram.sent.length, world.d1.rows("days")[0]!.sent], [2, 2]);
});

test("60 a day for a link: the last says so, the next is refused, and midnight begins anew", async () => {
  const world = new World();
  const { secret } = await world.linked();
  const statuses: number[] = [];
  for (let sent = 0; sent < 61; sent++) {
    statuses.push((await world.event(secret)).status);
    world.now += 10;
  }
  assert.deepEqual(statuses, [...Array(60).fill(200), 429]);
  assert.deepEqual(await why(await world.event(secret)), [429, '{"why":"day"}']);
  const isLast = world.telegram.sent.map(({ text }) => text.endsWith("\nThat was the last message for today."));
  assert.deepEqual([isLast.indexOf(true), isLast.length], [59, 60]);
  world.now = noon + 43_200;
  assert.equal((await world.event(secret)).status, 200);
  assert.deepEqual(world.d1.rows("days").map(({ sent }) => sent), [60, 1]);
  assert.equal(world.d1.rows("links")[0]!.sent, 1);
});

test("20,000 a day for all together, also when two come at once, and that is said first", async () => {
  const world = new World();
  const one = await world.linked(7), other = await world.linked(8);
  world.d1.sqlite.exec("UPDATE days SET sent = 19999");
  assert.deepEqual(await atOnce(world.event(one.secret), world.event(other.secret)), [[200, ""], [429, '{"why":"busy"}']]);
  assert.deepEqual(await why(await world.event(one.secret)), [429, '{"why":"busy"}']);
  assert.deepEqual(await why(await world.event("A".repeat(43))), [429, '{"why":"busy"}']);
  assert.equal(world.d1.rows("days")[0]!.sent, 20_000);
  assert.equal(world.telegram.sent.length, 1);
  world.now += 43_200;
  assert.equal((await world.event(other.secret)).status, 200);
});

test("a chat that blocked the bot loses this link", async () => {
  const world = new World();
  const { secret } = await world.linked(7);
  const other = await world.linked(7);
  world.telegram.next = [{ is: "blocked" }];
  assert.deepEqual(await why(await world.event(secret)), [410, ""]);
  assert.equal((await world.event(secret)).status, 401);
  assert.equal((await world.event(other.secret)).status, 200);
});

test("a short wait is waited for and then tried once more", async () => {
  for (const [second, status] of [[{ is: "sent" }, 200], [{ is: "later", seconds: 1 }, 502], [{ is: "blocked" }, 410], [{ is: "failed" }, 502]] as const) {
    const world = new World();
    const { secret } = await world.linked();
    world.telegram.next = [{ is: "later", seconds: 30 }, second];
    assert.equal((await world.event(secret)).status, status);
    assert.deepEqual([world.waited, world.telegram.sent.length], [[30], 2]);
    assert.equal(world.d1.rows("links").length, status === 410 ? 0 : 1);
    assert.equal(world.d1.rows("days")[0]!.sent, 1);
  }
});

test("those whom Telegram has sent away together do not all come back at one moment", async () => {
  for (const [seconds, chance, waited] of [[1, 0, 1], [1, 0.5, 6], [1, 1, 11], [25, 1, 30], [30, 1, 30]] as const) {
    const world = new World();
    world.chance = chance;
    const { secret } = await world.linked();
    world.telegram.next = [{ is: "later", seconds }];
    assert.equal((await world.event(secret)).status, 200);
    assert.deepEqual(world.waited, [waited]);
  }
});

test("a long wait and a failure are given up at once, and stay counted", async () => {
  for (const first of [{ is: "later", seconds: 31 }, { is: "failed" }] as const) {
    const world = new World();
    const { secret } = await world.linked();
    world.telegram.next = [first];
    assert.deepEqual(await why(await world.event(secret)), [502, ""]);
    assert.deepEqual([world.waited, world.telegram.sent.length, world.d1.rows("links")[0]!.sent], [[], 1, 1]);
  }
});

test("whoever sends /stop while the relay waits gets nothing more", async () => {
  const world = new World();
  const { secret } = await world.linked(7);
  world.telegram.next = [{ is: "later", seconds: 5 }];
  world.meanwhile = () => world.write(7, "/stop");
  assert.equal((await world.event(secret)).status, 401);
  assert.equal(world.telegram.sent.length, 1);
});

import assert from "node:assert/strict";
import { test } from "node:test";
import { D1Links } from "../src/d1Links.ts";
import { replies } from "../src/sentence.ts";
import { noon, World } from "./support/world.ts";

const day = 86_400;
const clean = (world: World) => new D1Links(world.d1).clean(world.now);

test("the cleaning takes links that nobody took after 15 minutes", async () => {
  const world = new World();
  await world.newLink();
  await world.linked();
  world.now += 899;
  await clean(world);
  assert.equal(world.d1.rows("links").length, 2);
  world.now += 1;
  await clean(world);
  assert.deepEqual(world.d1.rows("links").map(({ chat }) => chat), [7]);
});

test("the cleaning takes links unused for 90 days, and a message is a use", async () => {
  const world = new World();
  const used = await world.linked(7);
  await world.linked(8);
  world.now += 10;
  await world.event(used.secret);
  world.now = noon + 90 * day - 1;
  await clean(world);
  assert.equal(world.d1.rows("links").length, 2);
  world.now += 1;
  await clean(world);
  assert.deepEqual(world.d1.rows("links").map(({ chat }) => chat), [7]);
});

test("the cleaning empties the name once the link is 15 minutes old, and leaves the link", async () => {
  const world = new World();
  const { secret } = await world.linked();
  world.now += 899;
  await clean(world);
  assert.equal(world.d1.rows("links")[0]!.name, "Anna");
  world.now += 1;
  await clean(world);
  assert.equal(world.d1.rows("links")[0]!.name, null);
  assert.equal((await world.event(secret)).status, 200);
});

test("when D1 fails, at whichever statement, the Mac hears 503 and Telegram 200 without a word", async () => {
  const world = new World();
  const { secret } = await world.linked();
  const { code } = await world.newLink();
  const fails = async (after: number, act: () => Promise<Response>) => {
    world.d1.asked = [];
    world.d1.failsAfter = after;
    const answer = await act();
    world.d1.failsAfter = Infinity;
    return [answer.status, await answer.text()];
  };
  const sent = () => world.telegram.sent.length;
  assert.deepEqual(await fails(0, () => world.ask("POST", "/phone/link")), [503, ""]);
  assert.deepEqual(await fails(0, () => world.ask("GET", "/phone/link", { secret })), [503, ""]);
  assert.deepEqual(await fails(0, () => world.ask("DELETE", "/phone/link", { secret })), [503, ""]);
  assert.deepEqual(await fails(0, () => world.event(secret)), [503, ""]);
  assert.deepEqual(await fails(1, () => world.event("A".repeat(43))), [503, ""]);
  assert.deepEqual(await fails(0, () => world.write(7, "/stop")), [200, ""]);
  assert.deepEqual(await fails(0, () => world.write(7, `/start ${code}`)), [200, ""]);
  assert.equal(sent(), 0);

  world.telegram.next = [{ is: "later", seconds: 1 }];
  assert.deepEqual(await fails(1, () => world.event(secret)), [503, ""]); // not known whether it is still wanted
  assert.equal(sent(), 1);
  world.now += 10;
  world.telegram.next = [{ is: "blocked" }];
  assert.deepEqual(await fails(1, () => world.event(secret)), [503, ""]);

  for (const after of [0, 1]) {
    world.d1.asked = [];
    world.d1.failsAfter = after;
    await assert.rejects(clean(world));
  }
  world.d1.failsAfter = Infinity;
  world.now += 10;
  assert.equal((await world.event(secret)).status, 200); // nothing was half done
  assert.equal(await world.reply(8, `/start ${code}`), replies.connected);
});

test("what each route costs: the table in docs/phone.md", async () => {
  const world = new World();
  const { secret } = await world.linked(7);
  const { code } = await world.newLink();
  const costs = async (act: () => Promise<unknown>) => Object.values(await world.d1.count(act));
  // statements, rows changed, whole tables read
  assert.deepEqual(await costs(() => world.ask("POST", "/phone/link")), [1, 2, 0]);
  assert.deepEqual(await costs(() => world.ask("GET", "/phone/link", { secret })), [1, 0, 0]);
  assert.deepEqual(await costs(() => world.event(secret)), [1, 2, 0]);
  assert.deepEqual(await costs(() => world.event(secret)), [2, 0, 0]); // refused: too soon
  assert.deepEqual(await costs(() => world.event("x")), [0, 0, 0]);
  assert.deepEqual(await costs(() => world.write(7, `/start ${code}`)), [1, 1, 0]);
  assert.deepEqual(await costs(() => world.write(7, "hello")), [0, 0, 0]);
  world.now += 10;
  world.telegram.next = [{ is: "later", seconds: 1 }];
  assert.deepEqual(await costs(() => world.event(secret)), [2, 2, 0]);
  world.now += 10;
  world.telegram.next = [{ is: "blocked" }];
  assert.deepEqual(await costs(() => world.event(secret)), [2, 3, 0]);
  assert.deepEqual(await costs(() => world.write(7, "/stop")), [1, 1, 0]);
  assert.deepEqual(await costs(() => world.ask("DELETE", "/phone/link", { secret })), [1, 0, 0]);
  assert.deepEqual(await costs(() => clean(world)), [2, 0, 2]);
});

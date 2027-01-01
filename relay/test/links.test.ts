import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { noon, World } from "./support/world.ts";

test("a new link: a secret, an address with a code, and only the hashes of both are kept", async () => {
  const world = new World();
  const answer = await world.ask("POST", "/phone/link");
  assert.equal(answer.status, 200);
  assert.equal(answer.headers.get("cache-control"), "no-store");
  const made = (await answer.json()) as { secret: string; url: string };
  assert.deepEqual(Object.keys(made), ["secret", "url"]);
  assert.match(made.secret, /^[A-Za-z0-9_-]{43}$/);
  assert.match(made.url, /^https:\/\/t\.me\/invented_bot\?start=[A-Za-z0-9_-]{22}$/);
  const row = world.d1.rows("links")[0]!;
  const sha = (word: string) => new Uint8Array(createHash("sha256").update(word).digest());
  assert.deepEqual(row.secret, sha(made.secret));
  assert.deepEqual(row.code, sha(made.url.split("start=")[1]!));
  assert.deepEqual([row.chat, row.name, row.made, row.used, row.sent], [null, null, noon, noon, 0]);
});

test("no two links are alike, and every sign of base64url comes up", async () => {
  const world = new World();
  const links = await Promise.all(Array.from({ length: 200 }, () => world.newLink()));
  assert.equal(new Set(links.flatMap(({ secret, code }) => [secret, code])).size, 400);
  assert.equal(new Set(links.map(({ secret }) => secret).join("")).size, 64);
});

test("a new link has no body", async () => {
  const world = new World();
  assert.equal((await world.ask("POST", "/phone/link", { body: "{}" })).status, 400);
  assert.equal(world.d1.rows("links").length, 0);
});

test("the limit of an address comes before everything and is asked by address", async () => {
  const world = new World();
  const keys: string[] = [];
  let success = true;
  world.limit = { limit: async ({ key }) => (keys.push(key), { success }) };
  const headers = { "cf-connecting-ip": "192.0.2.1" };
  assert.equal((await world.ask("POST", "/phone/link", { headers })).status, 200);
  success = false;
  assert.equal((await world.ask("POST", "/phone/link", { headers, body: "{}" })).status, 429);
  assert.equal((await world.ask("POST", "/phone/link")).status, 429);
  assert.deepEqual(keys, ["192.0.2.1", "192.0.2.1", ""]);
  assert.equal(world.d1.rows("links").length, 1);
});

test("whoever has many addresses of IPv6 is one", async () => {
  const world = new World();
  let keys: string[] = [];
  world.limit = { limit: async ({ key }) => (keys.push(key), { success: true }) };
  for (const [key, addresses] of [
    ["2001:db8:1:2", ["2001:db8:1:2:3:4:5:6", "2001:db8:1:2::1", "2001:db8:1:2::", "2001:db8:1:2:ffff::9:1"]],
    ["2001:db8:0:0", ["2001:db8::1", "2001:db8:0:0:5::1", "2001:db8::5:6:7:8"]],
    ["2001:0:0:1", ["2001::1:5:6:7:8"]],
    ["0:0:0:0", ["::1", "::"]],
    ["192.0.2.1", ["192.0.2.1"]],
  ] as const) {
    keys = [];
    for (const address of addresses) await world.ask("POST", "/phone/link", { headers: { "cf-connecting-ip": address } });
    assert.deepEqual(keys, addresses.map(() => key));
  }
});

test("a limit of addresses that fails lets everybody pass", async () => {
  const world = new World();
  world.limit = { limit: () => Promise.reject(new Error("made up")) };
  assert.equal((await world.ask("POST", "/phone/link")).status, 200);
});

test("5,000 new links a day, also when two come at once, and the next day again", async () => {
  const world = new World();
  await world.newLink();
  world.d1.sqlite.exec("UPDATE days SET links = 4999");
  const both = await Promise.all([world.ask("POST", "/phone/link"), world.ask("POST", "/phone/link")]);
  assert.deepEqual(both.map(({ status }) => status).sort(), [200, 429]);
  assert.equal(world.d1.rows("days")[0]!.links, 5000);
  world.now += 43_199; // the last second of the day
  assert.equal((await world.ask("POST", "/phone/link")).status, 429);
  world.now += 1;
  assert.equal((await world.ask("POST", "/phone/link")).status, 200);
});

test("the state: waiting, then connected with a name, then without", async () => {
  const world = new World();
  const { secret, code } = await world.newLink();
  const state = async () => (await world.ask("GET", "/phone/link", { secret })).json();
  assert.deepEqual(await state(), { state: "waiting" });
  await world.write(7, `/start ${code}`, "Anna");
  assert.deepEqual(await state(), { state: "connected", name: "Anna" });
  world.d1.sqlite.exec("UPDATE links SET name = NULL");
  assert.deepEqual(await state(), { state: "connected" });
});

test("nobody learns a state without the secret", async () => {
  const world = new World();
  const { secret } = await world.newLink();
  for (const wrong of [undefined, "", secret.slice(1), `${secret}A`, "A".repeat(43), `${secret.slice(1)}!`]) {
    assert.equal((await world.ask("GET", "/phone/link", { secret: wrong })).status, 401);
  }
  assert.equal((await world.ask("GET", "/phone/link", { headers: { authorization: `Basic ${secret}` } })).status, 401);
});

test("disconnecting deletes this link alone, and is 204 whatever was there", async () => {
  const world = new World();
  const { secret } = await world.linked();
  const other = await world.linked();
  for (const some of [secret, secret, "A".repeat(43), "x", undefined]) assert.equal((await world.ask("DELETE", "/phone/link", { secret: some })).status, 204);
  assert.equal((await world.event(secret)).status, 401);
  assert.equal((await world.event(other.secret)).status, 200);
});

test("nothing else is there", async () => {
  const world = new World();
  for (const [method, path] of [["GET", "/"], ["GET", "/phone/"], ["PUT", "/phone/link"], ["HEAD", "/phone/link"], ["GET", "/phone/event"], ["GET", "/phone/telegram"], ["POST", "/phone/link/"], ["POST", "/link"]] as const) {
    assert.equal((await world.ask(method, path)).status, 404, `${method} ${path}`);
  }
  assert.equal(world.d1.asked.length, 0);
});

test("over a line that is open to all nothing is there either", async () => {
  const world = new World();
  const { secret } = await world.linked();
  world.d1.asked = [];
  for (const [method, path] of [["GET", "/phone/link"], ["POST", "/phone/link"], ["DELETE", "/phone/link"], ["POST", "/phone/event"], ["POST", "/phone/telegram"]] as const) {
    assert.equal((await world.ask(method, path, { secret, protocol: "http" })).status, 404, `${method} ${path}`);
  }
  assert.equal(world.d1.asked.length, 0);
});

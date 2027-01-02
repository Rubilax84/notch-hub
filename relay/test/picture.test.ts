import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";
import type { Event } from "../src/event.ts";
import { pictureOf } from "../src/picture.ts";

const shown: [object, string][] = [
  [{ kind: "waits" }, "waiting"],
  ...["command", "edit", "read", "web", "tool"].map((what): [object, string] => [{ kind: "waits", what }, "waiting"]),
  [{ kind: "waits", what: "question" }, "question"],
  [{ kind: "waits", what: "plan" }, "plan"],
  [{ kind: "failed", why: "limit" }, "stopped"],
  [{ kind: "build" }, "build"],
  [{ kind: "review" }, "review"],
  [{ kind: "start" }, "start"],
  [{ kind: "test" }, "test"],
];

test("which picture stands above what", () => {
  for (const [event, picture] of shown) assert.equal(pictureOf({ agent: "claude", ...event } as Event), picture);
});

test("each of them is there, as a JPEG that Telegram takes, and nothing else is given out but what wrangler leaves out", () => {
  const folder = new URL("../public/", import.meta.url);
  const files = readdirSync(folder, { recursive: true, withFileTypes: true }).filter((entry) => entry.isFile() && ![".DS_Store", ".assetsignore"].includes(entry.name));
  assert.deepEqual(files.map(({ name }) => name).sort(), [...new Set(shown.map(([, picture]) => `${picture}.jpg`))].sort());
  for (const { name } of files) {
    const bytes = readFileSync(new URL(`phone/picture/${name}`, folder));
    assert.deepEqual([...bytes.subarray(0, 3)], [0xff, 0xd8, 0xff], name);
    assert.ok(bytes.length > 20_000 && bytes.length < 400_000, name);
  }
});

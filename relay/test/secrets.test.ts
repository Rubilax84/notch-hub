import assert from "node:assert/strict";
import { test } from "node:test";
import { isSame } from "../src/secrets.ts";

test("a word is the same as itself alone: every byte of the hashes counts", async () => {
  assert.equal(await isSame("word", "word"), true);
  const others = await Promise.all(Array.from({ length: 2_000 }, (_, number) => isSame("word", `word${number}`)));
  assert.ok(!others.includes(true));
});

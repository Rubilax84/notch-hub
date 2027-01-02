import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { sessionName } from "../src/sessionName.ts";

interface SharedName {
  name: string;
  words: string | null;
}
const names = JSON.parse(readFileSync(new URL("sessionNames.json", import.meta.url), "utf8")) as SharedName[];
const passed = names.map(({ name }) => sessionName(name)).filter((words) => words !== null);

test("every shared name is what the file says", () => {
  assert.ok(names.length >= 100 && passed.length >= 60);
  for (const { name, words } of names) assert.equal(sessionName(name), words, JSON.stringify(name));
});

/** The Mac has sent it through the same rule before. */
test("what has passed passes again as it is", () => {
  for (const words of passed) assert.equal(sessionName(words), words, JSON.stringify(words));
});

test("nothing of what has passed can be tapped or is markup, and none is too long", () => {
  for (const words of passed) {
    assert.ok([...words].length <= 40, words);
    assert.ok(!/[@#/\\<>:_*`[\]|~$^={}"“”\n\u200b-\u200f\u202a-\u202e\u2060-\u2069]/u.test(words), words);
    assert.ok(!/\p{L}\.[\p{L}\p{Nd}]|\p{Nd}{5}|\p{Nd}\.\p{Nd}+\.\p{Nd}+\.\p{Nd}/u.test(words), words);
  }
});

test("half a sign, which JSON can bring, is none", () => {
  assert.equal(sessionName("\ud83d shop \ude80"), "shop");
});

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { projectName } from "../src/projectName.ts";

interface SharedName {
  name: string;
  words: string | null;
}
const names = JSON.parse(readFileSync(new URL("names.json", import.meta.url), "utf8")) as SharedName[];

test("every shared name is what the file says", () => {
  assert.ok(names.length >= 80);
  for (const { name, words } of names) assert.equal(projectName(name), words, JSON.stringify(name));
});

test("four digits pass and five do not, however they are spread", () => {
  assert.equal(projectName("shop12-34"), "shop12 34");
  assert.equal(projectName("shop12-345"), null);
});

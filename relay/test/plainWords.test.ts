import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { askedQuestion, sessionName } from "../src/plainWords.ts";

interface SharedName {
  name: string;
  words: string | null;
}
const shared = <Shared>(file: string) => JSON.parse(readFileSync(new URL(file, import.meta.url), "utf8")) as Shared[];
const names = shared<SharedName>("sessionNames.json");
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
  for (const all of passed) {
    assert.ok([...all].length <= 40, all);
    // A time, single letters such as "e.g." and two years are all that may look like a part of something else.
    const words = all
      .replace(/(?<![\p{L}\p{M}\p{Nd}.:])\d{1,2}:\d\d(?![\p{L}\p{M}\p{Nd}:])/gu, " ")
      .replace(/(?<![\p{L}\p{M}\p{Nd}.-])\p{L}(?:\.\p{L}){1,2}(?=\.(?:[ )]|$)|…)/gu, " ");
    assert.ok(!/[@#/\\<>:_*`[\]|~$^={}"“”\n\u200b-\u200f\u202a-\u202e\u2060-\u2069]/u.test(words), words);
    assert.ok(!/\p{L}\.[\p{L}\p{Nd}]|\p{Nd}{5}|\p{Nd}\.\p{Nd}+\.\p{Nd}+\.\p{Nd}/u.test(words), words);
  }
});

test("half a sign, which JSON can bring, is none", () => {
  assert.equal(sessionName("\ud83d shop \ude80"), "shop");
});

test("every shared question is what the file says, and passes again as it is", () => {
  const questions = shared<{ question: string; words: string | null }>("questions.json");
  assert.ok(questions.length >= 12);
  for (const { question, words } of questions) {
    assert.equal(askedQuestion(question), words, JSON.stringify(question));
    if (words !== null) assert.ok(askedQuestion(words) === words && [...words].length <= 200, words);
  }
});

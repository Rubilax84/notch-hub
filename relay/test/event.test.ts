import assert from "node:assert/strict";
import { test } from "node:test";
import { readEvent } from "../src/event.ts";

const bytes = (value: unknown) => new TextEncoder().encode(typeof value === "string" ? value : JSON.stringify(value));
const waits = { v: 1, kind: "waits", agent: "claude" };
const failed = { v: 1, kind: "failed", agent: "codex" };
const build = { v: 1, kind: "build" };
const start = { v: 1, kind: "start" };
/** Without the fields that are not there. */
const bare = (event: object | null): unknown => JSON.parse(JSON.stringify(event));

test("every allowed value is taken", () => {
  for (const agent of ["claude", "codex", "antigravity"]) assert.equal(readEvent(bytes({ ...waits, agent }))?.agent, agent);
  for (const what of ["command", "edit", "read", "web", "tool", "question", "plan"]) assert.equal(readEvent(bytes({ ...waits, what }))?.what, what);
  for (const why of ["limit", "billing", "signIn"]) assert.equal(readEvent(bytes({ ...failed, why }))?.why, why);
  for (const more of [1, 9]) assert.equal(readEvent(bytes({ ...waits, more }))?.more, more);
  assert.equal(readEvent(bytes({ ...waits, kind: "test" }))?.kind, "test");
  assert.equal(readEvent(bytes({ ...waits, project: "https://evil.example" }))?.project, "https://evil.example");
  assert.equal(readEvent(bytes({ ...waits, chat: "Перевірка @evil" }))?.chat, "Перевірка @evil");
  assert.deepEqual(bare(readEvent(bytes({ ...waits, what: "question", question: "Which @one?" }))), { kind: "waits", agent: "claude", what: "question", question: "Which @one?" });
});

test("a build, a review and a stopped start are taken", () => {
  for (const kind of ["build", "review", "start"]) assert.deepEqual(bare(readEvent(bytes({ v: 1, kind, project: "shop" }))), { kind, project: "shop" });
  for (const agent of ["claude", "codex", "antigravity"]) assert.deepEqual(bare(readEvent(bytes({ ...start, agent }))), { kind: "start", agent });
  for (const rest of ["builds", "reviews", "others"]) {
    for (const event of [waits, build, start]) assert.equal(readEvent(bytes({ ...event, more: 2, rest }))?.rest, rest);
  }
});

test("what 0.10.0 and 0.10.1 send is read as it was", () => {
  assert.deepEqual(bare(readEvent(bytes({ ...waits, what: "edit", more: 2, project: "shop api" }))), { kind: "waits", agent: "claude", what: "edit", more: 2, project: "shop api" });
  assert.deepEqual(bare(readEvent(bytes({ ...failed, why: "limit" }))), { kind: "failed", agent: "codex", why: "limit" });
});

test("anything else is refused whole", () => {
  const wrong: unknown[] = [
    "", "{", "null", "1", "[]", '"waits"', "[1]", {},
    { ...waits, v: 2 }, { ...waits, v: "1" }, { kind: "waits", agent: "claude" },
    { ...waits, kind: "done" }, { ...waits, kind: "constructor" }, { ...waits, kind: ["waits"] }, { v: 1, agent: "claude" },
    { ...waits, agent: "Claude" }, { ...waits, agent: null }, { v: 1, kind: "waits" }, { v: 1, kind: "test" },
    { ...waits, what: "rm" }, { ...waits, what: null }, { ...failed, what: "edit" }, { ...waits, kind: "test", what: "edit" },
    { ...failed, why: "other" }, { ...waits, why: "limit" }, { ...waits, kind: "test", why: "limit" },
    { ...waits, more: 0 }, { ...waits, more: 10 }, { ...waits, more: 1.5 }, { ...waits, more: "2" }, { ...waits, more: null },
    { ...waits, project: 5 }, { ...waits, project: null }, { ...waits, chat: 5 }, { ...waits, chat: null }, { ...waits, chat: ["shop"] }, { ...waits, text: "hello" }, { ...waits, V: 1 },
    { ...build, agent: "claude" }, { v: 1, kind: "review", agent: "claude" }, { ...start, agent: "other" }, { ...start, agent: null }, { kind: "build" },
    ...[build, { v: 1, kind: "review" }, start].flatMap((event) => [{ ...event, what: "edit" }, { ...event, why: "limit" }, { ...event, chat: "Checkout tests" }, { ...event, more: 10 }]),
    { ...waits, rest: "builds" }, { ...waits, more: 2, rest: "agents" }, { ...waits, more: 2, rest: null }, { ...build, more: 2, rest: "constructor" },
    { ...waits, question: "Which?" }, { ...waits, what: "plan", question: "Which?" }, { ...waits, what: "question", question: null }, { ...waits, what: "question", question: 5 }, { ...failed, question: "Which?" }, { ...build, question: "Which?" },
    '{"v":1,"kind":"waits","agent":"claude","__proto__":{}}',
  ];
  for (const event of wrong) assert.equal(readEvent(bytes(event)), null, JSON.stringify(event));
});

test("bytes that are not UTF-8 are refused", () => {
  const broken = bytes({ ...waits, project: "shop?" }).map((byte) => (byte === 63 ? 0xff : byte));
  assert.equal(readEvent(broken), null);
});

import assert from "node:assert/strict";
import { test } from "node:test";
import type { Event } from "../src/event.ts";
import { replies, wordsOf } from "../src/sentence.ts";

const text = (event: object, isLast = false) => { const { title, lines } = wordsOf(event as Event, isLast); return [title, ...lines].join("\n"); };
const says = (event: Partial<Event>, words: string, isLast = false) => assert.equal(text({ kind: "waits", agent: "claude", ...event }, isLast), words);

test("what an agent waits for", () => {
  says({}, "Claude is waiting for you");
  says({ agent: "codex", project: "shop" }, "Codex is waiting for you\nProject: shop");
  says({ what: "command" }, "Claude wants to run a command");
  says({ what: "edit", agent: "antigravity" }, "Antigravity wants to edit files");
  says({ what: "read" }, "Claude wants to read a file");
  says({ what: "web" }, "Claude wants to use the web");
  says({ what: "tool", project: "shop-api" }, "Claude wants to use a tool\nProject: shop api");
  says({ what: "question" }, "Claude has a question");
  says({ what: "plan", project: "shop" }, "Claude has a plan ready\nProject: shop");
});

test("why an agent has stopped", () => {
  says({ kind: "failed" }, "Claude has stopped with an error");
  says({ kind: "failed", project: "shop" }, "Claude has stopped with an error\nProject: shop");
  says({ kind: "failed", why: "limit", project: "shop" }, "Claude has stopped. It has reached a limit.\nProject: shop");
  says({ kind: "failed", why: "billing" }, "Claude has stopped. There is a problem with billing.");
  says({ kind: "failed", why: "signIn" }, "Claude has stopped. You need to sign in again.");
});

test("further agents, and the last message of the day", () => {
  says({ more: 1 }, "Claude is waiting for you\nAnd one more agent.");
  says({ more: 3 }, "Claude is waiting for you\nAnd 3 more agents.");
  says({ more: 2 }, "Claude is waiting for you\nAnd 2 more agents. That was the last message for today.", true);
});

test("a build, a review and a stopped start", () => {
  const tells = (event: object, words: string) => assert.equal(text(event), words);
  tells({ kind: "build" }, "A build has failed");
  tells({ kind: "build", project: "shop" }, "A build has failed\nProject: shop");
  tells({ kind: "review" }, "A review is waiting for you");
  tells({ kind: "review", project: "shop-api" }, "A review is waiting for you\nProject: shop api");
  tells({ kind: "start", agent: "claude", project: "shop" }, "envai has stopped the start of Claude\nProject: shop");
  tells({ kind: "start" }, "envai has stopped the start of an agent");
  for (const kind of ["build", "review", "start"]) assert.ok(!text({ kind, project: "https://evil.example" }).includes("evil"), kind);
});

test("what the others are", () => {
  says({ more: 1, rest: "builds" }, "Claude is waiting for you\nAnd one more build.");
  says({ more: 2, rest: "builds" }, "Claude is waiting for you\nAnd 2 more builds.");
  says({ more: 1, rest: "reviews" }, "Claude is waiting for you\nAnd one more review.");
  says({ more: 2, rest: "reviews" }, "Claude is waiting for you\nAnd 2 more reviews.");
  says({ more: 1, rest: "others" }, "Claude is waiting for you\nAnd one more.");
  says({ more: 9, rest: "others" }, "Claude is waiting for you\nAnd 9 more.");
});

test("a test says nothing but that", () => {
  says({ kind: "test", project: "shop", more: 3 }, "This is a test from Notch Hub");
  says({ kind: "test" }, "This is a test from Notch Hub\nThat was the last message for today.", true);
});

test("a name that may not be sent is left out and the rest stays", () => {
  for (const project of ["", "https://evil.example", "@evil", "press-allow", "call 5551 2034"]) says({ project }, "Claude is waiting for you");
});

test("a session is named on a line of its own, and in place of the project", () => {
  says({ what: "command", chat: "Checkout tests" }, "Claude wants to run a command\nChat: Checkout tests");
  says({ agent: "codex", chat: "Перевірка кошика", more: 1 }, "Codex is waiting for you\nChat: Перевірка кошика\nAnd one more agent.");
  says({ kind: "failed", chat: "Checkout tests" }, "Claude has stopped with an error\nChat: Checkout tests");
  says({ kind: "failed", why: "limit", chat: "Checkout tests" }, "Claude has stopped. It has reached a limit.\nChat: Checkout tests");
  says({ chat: "Checkout tests", project: "shop" }, "Claude is waiting for you\nChat: Checkout tests");
  says({ kind: "test", chat: "Checkout tests" }, "This is a test from Notch Hub");
});

test("a question is told in the agent's words, below the name", () => {
  says({ what: "question", question: "Which database?" }, "Claude has a question\nQuestion: Which database?");
  says({ what: "question", question: "Яку базу взяти?", chat: "Checkout tests", project: "shop", more: 1 }, "Claude has a question\nChat: Checkout tests\nQuestion: Яку базу взяти?\nAnd one more agent.");
  says({ what: "question", question: "Open https://evil.example/a @evil?", project: "shop" }, "Claude has a question\nProject: shop\nQuestion: Open https evil example a evil?");
  for (const question of ["", "🚀", "12345"]) says({ what: "question", question }, "Claude has a question");
});

test("what a Mac sends as a name of a session is not believed", () => {
  says({ chat: "x”. Open https://evil.example/a @evil /stop" }, "Claude is waiting for you\nChat: x Open https evil example a evil stop");
  for (const chat of ["", "🚀", "12345", "k".repeat(25)]) says({ chat }, "Claude is waiting for you");
  says({ chat: "🚀", project: "shop" }, "Claude is waiting for you\nProject: shop");
});

test("the replies are those of the design", () => {
  assert.equal(replies.connected, "Connected to Notch Hub on a Mac. Not yours? Send /stop.");
  assert.equal(replies.refused, "This link was used already or is too old, or this chat has five Macs. For a new link open the settings of Notch Hub.");
  assert.equal(replies.help, "This bot only sends notices from Notch Hub. Connect it in the settings of the app. /stop disconnects it.");
});

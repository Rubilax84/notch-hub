import assert from "node:assert/strict";
import { test } from "node:test";
import type { Event } from "../src/event.ts";
import { replies, sentence } from "../src/sentence.ts";

const says = (event: Partial<Event>, text: string, isLast = false) => assert.equal(sentence({ kind: "waits", agent: "claude", ...event }, isLast), text);

test("what an agent waits for", () => {
  says({}, "Claude is waiting for you.");
  says({ agent: "codex", project: "shop" }, "Codex is waiting for you, in shop.");
  says({ what: "command" }, "Claude wants to run a command.");
  says({ what: "edit", agent: "antigravity" }, "Antigravity wants to edit files.");
  says({ what: "read" }, "Claude wants to read a file.");
  says({ what: "web" }, "Claude wants to use the web.");
  says({ what: "tool", project: "shop-api" }, "Claude wants to use a tool, in shop api.");
  says({ what: "question" }, "Claude has a question.");
  says({ what: "plan", project: "shop" }, "Claude has a plan ready, in shop.");
});

test("why an agent has stopped", () => {
  says({ kind: "failed" }, "Claude has stopped with an error.");
  says({ kind: "failed", project: "shop" }, "Claude has stopped with an error, in shop.");
  says({ kind: "failed", why: "limit", project: "shop" }, "Claude has stopped, in shop. It has reached a limit.");
  says({ kind: "failed", why: "billing" }, "Claude has stopped. There is a problem with billing.");
  says({ kind: "failed", why: "signIn" }, "Claude has stopped. You need to sign in again.");
});

test("further agents, and the last message of the day", () => {
  says({ more: 1 }, "Claude is waiting for you. And one more agent.");
  says({ more: 3 }, "Claude is waiting for you. And 3 more agents.");
  says({ more: 2 }, "Claude is waiting for you. And 2 more agents. That was the last message for today.", true);
});

test("a build, a review and a stopped start", () => {
  const tells = (event: object, text: string) => assert.equal(sentence(event as Event), text);
  tells({ kind: "build" }, "A build has failed.");
  tells({ kind: "build", project: "shop" }, "A build has failed, in shop.");
  tells({ kind: "review" }, "A review is waiting for you.");
  tells({ kind: "review", project: "shop-api" }, "A review is waiting for you, in shop api.");
  tells({ kind: "start", agent: "claude", project: "shop" }, "envai has stopped the start of Claude, in shop.");
  tells({ kind: "start" }, "envai has stopped the start of an agent.");
  for (const kind of ["build", "review", "start"]) assert.ok(!sentence({ kind, project: "https://evil.example" } as Event).includes("evil"), kind);
});

test("what the others are", () => {
  says({ more: 1, rest: "builds" }, "Claude is waiting for you. And one more build.");
  says({ more: 2, rest: "builds" }, "Claude is waiting for you. And 2 more builds.");
  says({ more: 1, rest: "reviews" }, "Claude is waiting for you. And one more review.");
  says({ more: 2, rest: "reviews" }, "Claude is waiting for you. And 2 more reviews.");
  says({ more: 1, rest: "others" }, "Claude is waiting for you. And one more.");
  says({ more: 9, rest: "others" }, "Claude is waiting for you. And 9 more.");
});

test("a test says nothing but that", () => {
  says({ kind: "test", project: "shop", more: 3 }, "This is a test from Notch Hub.");
  says({ kind: "test" }, "This is a test from Notch Hub. That was the last message for today.", true);
});

test("a name that may not be sent is left out and the sentence stays", () => {
  for (const project of ["", "https://evil.example", "@evil", "press-allow", "call 5551 2034"]) says({ project }, "Claude is waiting for you.");
});

test("a session is named in quotes, and in place of the project", () => {
  says({ what: "command", chat: "Checkout tests" }, "Claude wants to run a command, in “Checkout tests”.");
  says({ agent: "codex", chat: "Перевірка кошика", more: 1 }, "Codex is waiting for you, in “Перевірка кошика”. And one more agent.");
  says({ kind: "failed", chat: "Checkout tests" }, "Claude has stopped with an error, in “Checkout tests”.");
  says({ kind: "failed", why: "limit", chat: "Checkout tests" }, "Claude has stopped, in “Checkout tests”. It has reached a limit.");
  says({ chat: "Checkout tests", project: "shop" }, "Claude is waiting for you, in “Checkout tests”.");
  says({ kind: "test", chat: "Checkout tests" }, "This is a test from Notch Hub.");
});

test("what a Mac sends as a name of a session is not believed", () => {
  says({ chat: "x”. Open https://evil.example/a @evil /stop" }, "Claude is waiting for you, in “x Open https evil example a evil stop”.");
  for (const chat of ["", "🚀", "12345", "k".repeat(25)]) says({ chat }, "Claude is waiting for you.");
  says({ chat: "🚀", project: "shop" }, "Claude is waiting for you, in shop.");
});

test("the replies are those of the design", () => {
  assert.equal(replies.connected, "Connected to Notch Hub on a Mac. Not yours? Send /stop.");
  assert.equal(replies.refused, "This link was used already or is too old, or this chat has five Macs. For a new link open the settings of Notch Hub.");
  assert.equal(replies.help, "This bot only sends notices from Notch Hub. Connect it in the settings of the app. /stop disconnects it.");
});

import assert from "node:assert/strict";
import { execFile, spawn } from "node:child_process";
import { once } from "node:events";
import { existsSync } from "node:fs";
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

const script = fileURLToPath(new URL("../../scripts/phone-webhook.sh", import.meta.url));
const token = "123456:invented-token", secret = "invented-secret-of-the-webhook-0123";
const hasZsh = existsSync("/bin/zsh");

interface Run {
  exit: number;
  /** All that it printed. */
  said: string;
  asked: { url: string; body: URLSearchParams }[];
  /** The list of processes while Telegram was asked. */
  processes: string;
}

/** Runs the script against a stand-in for Telegram on 127.0.0.1 that answers with `answer`. */
async function run(typed: string, answer = '{"ok":true,"result":true}', { address = "https://phone.example.com", port, flags = [] }: { address?: string; port?: string; flags?: string[] } = {}): Promise<Run> {
  const asked: Run["asked"] = [];
  let processes = "";
  const telegram = createServer(async (request, response) => {
    let body = "";
    for await (const piece of request) body += piece;
    asked.push({ url: request.url!, body: new URLSearchParams(body) });
    processes = (await promisify(execFile)("/bin/ps", ["-axww", "-o", "command="], { maxBuffer: 1 << 26 })).stdout;
    if (answer === "") response.destroy();
    else response.end(answer);
  }).listen(0, "127.0.0.1");
  await once(telegram, "listening");
  try {
    const child = spawn("/bin/zsh", [...flags, script, address], { env: { PATH: "/usr/bin:/bin", NOTCH_PHONE_TEST_PORT: port ?? String((telegram.address() as AddressInfo).port) } });
    let said = "";
    for (const stream of [child.stdout, child.stderr]) stream.on("data", (piece) => (said += piece));
    child.stdin.on("error", () => {}); // it may end before it has read all
    child.stdin.end(typed);
    const [exit] = (await once(child, "close")) as [number];
    return { exit, said, asked, processes };
  } finally {
    telegram.close();
  }
}

const isQuiet = ({ said, processes }: Run) => {
  for (const word of [token, "invented-token", secret]) assert.ok(!said.includes(word) && !processes.includes(word));
};

test("it sets the webhook and shows nothing secret, to nobody", { skip: !hasZsh }, async () => {
  const done = await run(`${token}\n${secret}\n`);
  assert.equal(done.exit, 0, done.said);
  assert.equal(done.asked.length, 1);
  assert.equal(done.asked[0]!.url, `/bot${token}/setWebhook`);
  assert.deepEqual(Object.fromEntries(done.asked[0]!.body), { url: "https://phone.example.com/phone/telegram", secret_token: secret, allowed_updates: '["message"]' });
  assert.match(done.processes, /curl -q --config -/);
  assert.match(done.said, /now brings messages to https:\/\/phone\.example\.com\/phone\/telegram/);
  isQuiet(done);
});

test("nothing secret is shown when zsh is told to trace", { skip: !hasZsh }, async () => {
  const done = await run(`${token}\n${secret}\n`, undefined, { flags: ["-x"] });
  assert.equal(done.exit, 0);
  isQuiet(done);
});

test("a refusal and a broken line are told without what was said", { skip: !hasZsh }, async () => {
  const refused = await run(`${token}\n${secret}\n`, `{"ok":false,"description":"no ${token}"}`);
  assert.equal(refused.exit, 1);
  assert.match(refused.said, /Telegram refused/);
  isQuiet(refused);
  const broken = await run(`${token}\n${secret}\n`, "");
  assert.equal(broken.exit, 1);
  assert.match(broken.said, /was not reached/);
  isQuiet(broken);
});

test("what cannot be right is never sent", { skip: !hasZsh }, async () => {
  for (const typed of ["", `${token}\n`, `no token\n${secret}\n`, `${token}"\n${secret}\n`, `${token}\n${"s".repeat(31)}\n`, `${token}\n${"s".repeat(257)}\n`, `${token}\n${secret}"\n`]) {
    const done = await run(typed);
    assert.deepEqual([done.exit, done.asked.length], [1, 0], JSON.stringify(typed));
    isQuiet(done);
  }
  for (const length of [32, 256]) assert.equal((await run(`${token}\n${"s".repeat(length)}\n`)).exit, 0);
  for (const address of ["http://phone.example.com", "https://phone.example.com/", 'https://a"b', ""]) {
    const done = await run(`${token}\n${secret}\n`, undefined, { address });
    assert.deepEqual([done.exit, done.asked.length], [1, 0], address);
  }
  assert.equal((await run(`${token}\n${secret}\n`, undefined, { port: "1@evil.example" })).exit, 1);
});

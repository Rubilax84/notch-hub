/**
 * The whole relay on 127.0.0.1, over http, with the made-up Telegram, clock and D1 of the tests. For tests of whoever asks it, such as
 * Tests/PhoneRelayTests/RelayTrialTests.swift. Prints its port, and ends when its standard input does.
 *
 *     node relay/test/support/server.ts
 */
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import type { Delivery } from "../../src/telegram.ts";
import { World } from "./world.ts";

const world = new World();

/** What a test does in the place of a person, of Telegram and of time. */
const trials: Record<string, (said: string) => unknown> = {
  "/trial/write": (said) => world.reply(7, said),
  "/trial/sent": () => world.telegram.sent.map(({ text }) => text),
  "/trial/next": (said) => world.telegram.next.push({ is: said } as Delivery),
  "/trial/pass": (said) => (world.now += Number(said)),
  "/trial/links": () => world.d1.rows("links").length,
};

const server = createServer(async (request, response) => {
  const pieces: Buffer[] = [];
  for await (const piece of request) pieces.push(piece as Buffer);
  const body = Buffer.concat(pieces), path = request.url ?? "/", trial = trials[path];
  if (trial) return response.end(JSON.stringify(await trial(body.toString())));
  const headers = Object.fromEntries(Object.entries(request.headers).filter(([, value]) => typeof value === "string")) as Record<string, string>;
  const answer = await world.ask(request.method ?? "GET", path, { headers, body: body.length > 0 ? body : undefined });
  response.writeHead(answer.status, Object.fromEntries(answer.headers));
  response.end(Buffer.from(await answer.arrayBuffer()));
});
server.listen(0, "127.0.0.1", () => console.log((server.address() as AddressInfo).port));
process.stdin.on("end", () => process.exit()).resume();

# Notices on the phone

**Status: only the relay is built, and it runs nowhere yet.** The Mac's side (the tab "Phone" in the settings, when a notice is due, the sending itself) is not there, so the app has nothing of this. What is said here of the Mac is what the relay expects of it.

## What it does

One Telegram bot for all users of Notch Hub. A Mac tells a relay of ours that an agent waits or has stopped; the relay writes one of its own sentences to the chat that was linked with this Mac. One way only: nothing in the chat can answer a request, and the relay has no way to reach a Mac.

- **Connect.** The Mac asks for a link and shows it; it opens the bot with a code in it. Whoever presses Start there has connected the chat: "Connected to Notch Hub on a Mac. Not yours? Send /stop." A code works once and for 15 minutes. A chat can have 5 Macs; a sixth is refused, as a code that was used or is too old: "This link was used already or is too old, or this chat has five Macs."
- **Notices.** "Claude wants to run a command, in shop." "Codex has stopped. It has reached a limit." Never the command, the question or a file.
- **The name of a project** is sent only if the user wants it, and only if it is one to three plain words: the rule of the voice ([voice.md](voice.md)), and at most 4 digits altogether, for a phone may make a number of more. Otherwise the sentence goes without it.
- **/stop** in the chat deletes all its links. Anything else that is written there gets a short help. Groups, edited messages and everything without a text get no answer.
- **Limits:** 10 s between two messages of a Mac, 60 a day, and the 60th says that it is the last. For all users together 20,000 messages and 500 new links a day, in UTC.

## How it is built

`relay/` is a Cloudflare Worker in TypeScript with a D1 database. It has no dependency and no build step; wrangler bundles it. Node runs the same files for the tests.

| File in `relay/src` | Its one job |
| --- | --- |
| `index.ts` | `fetch` and `scheduled`: puts the parts together |
| `relay.ts` | Which route answers; 503 when the store fails |
| `linkRoutes.ts`, `eventRoute.ts`, `chatRoute.ts` | The routes |
| `event.ts` | What a Mac may tell, and refusing everything else |
| `sentence.ts` | Every sentence the relay can write |
| `projectName.ts` | Which name may stand in one |
| `links.ts`, `d1Links.ts` | The store: small interfaces for each route, and D1 behind them |
| `telegram.ts`, `botTelegram.ts` | Sending: the interface, and Telegram's Bot API behind it |
| `newLinkLimit.ts` | New links of one address, by Cloudflare's rate limiting, if it is there |
| `limits.ts` | Every number |
| `secrets.ts`, `body.ts`, `json.ts`, `answers.ts`, `time.ts` | Random words and hashes, reading at most so much, strict JSON, the form of an answer, the clock |

### Routes

JSON over HTTPS. `secret` is 43 signs of base64url (32 random bytes) in `Authorization: Bearer …`.

| Route | Checks, in order | Answers |
| --- | --- | --- |
| `POST /phone/link`, no body | address (5 in 60 s), no body, new links today | 200 `{"secret","url"}`; 400; 429 |
| `GET /phone/link` | secret | 200 `{"state":"waiting"}` or `{"state":"connected","name":"…"}`; 401. `name` is missing once it was deleted, and when Telegram sent none |
| `DELETE /phone/link` | – | 204, also when there was none |
| `POST /phone/event` | 512 bytes, shape, form of the secret; then all messages today, the link, 10 s, 60 a day | 200 sent; 400; 401 not linked; 410 the chat blocked the bot and the link is deleted; 429 `{"why":"soon"\|"day"\|"busy"}`; 502 Telegram did not take it |
| `POST /phone/telegram` | the secret of the webhook, 16 KB, private chat with a text | always 200; the reply stands in the body |

503 is a failure of D1, 404 everything else. The webhook answers 200 even then, without a reply: Telegram would bring the same message again and again.

An event: `v` is 1; `kind` is `waits`, `failed` or `test`; `agent` is `claude`, `codex` or `antigravity`, needed for a test as well. Optional: `what` for `waits` (`command`, `edit`, `read`, `web`, `tool`, `question`, `plan`), `why` for `failed` (`limit`, `billing`, `signIn`), `more` (1 to 9 further agents), `project`. An unknown field or value is 400.

### What must stay so

- **A limit is checked and counted by one statement**, so two at once cannot both pass. The triggers in `schema.sql` count the day for all users inside of that same statement.
- **Counted before it is sent.** A message that Telegram did not take is counted all the same.
- **Never sent twice.** Only when Telegram itself says "later" (429), in at most 30 s, it is tried once more, and only if the link is still there: `/stop` may have come meanwhile. The Mac does not repeat anything. Two tries of 7 s and the 30 s stay under the 45 s the Mac is to wait.
- **The rule for names is in two places**, `SpokenName` and `projectName.ts`. Both are held to `relay/test/names.json`. There `words` is what may be sent and `aloud` what the voice may say of a name that only has too many digits.

## Performance

Counted by a test ("what each route costs"): statements, each one round trip to D1, and changed rows. The rows of D1's bill are worked out from that by its rule that an entry of an index counts as a row.

| Route | Statements | Rows changed | Rows written, with indexes | Rows read, about |
| --- | --- | --- | --- | --- |
| New link | 1 | 2 | 3 | 2 |
| State | 1 | 0 | 0 | 1 |
| Event, sent | 1 | 2 | 2 | 3 |
| Event, refused by a limit or an unknown secret | 2 | 0 | 0 | 5 |
| Event, sent at the second try | 2 | 2 | 2 | 4 |
| Event, the chat blocked the bot | 2 | 3 | 5 | 4 |
| `/start` with a code | 1 | 1 | 3 | 2, and the links of the chat (5 at most) |
| `/stop`, disconnecting | 1 | 1 for each link | 3 for each link | 1 for each link |
| Wrong body, secret of a wrong form, help, odd updates | 0 | 0 | 0 | 0 |
| The cleaning, once an hour | 2 | what it cleans | | twice all links |

No route reads a whole table; the cleaning does, so a day of it costs 48 times all links. The free plan has 5 million rows read, 100,000 rows written and 100,000 requests a day, the last for the whole account. At the ceiling of 20,000 messages that is 40,000 rows written and 60,000 read, which leaves the cleaning room for about 100,000 links. Beyond a limit requests fail; nobody is billed without the paid plan.

## Security

What is kept: for a link, SHA-256 of its secret and of its unused code, the id of the chat, times and counts; the first name in Telegram until the cleaning after the link is 15 minutes old; two numbers for each day. A link nobody took goes after 15 minutes, one without a message for 90 days goes too. Not kept: what was sent, names of projects, addresses. Nothing is logged: `observability` is off and the code writes no line.

- No text of a stranger reaches a chat: an event has fixed values, and a name passes only as letters, digits and spaces.
- The webhook believes only whoever has `WEBHOOK_SECRET`, compared in constant time, and nobody when it is not set.
- The bot's token is a part of Telegram's address. So errors of that request are never passed on, and redirects are not followed.
- Bodies are read up to their limit and no further, whatever `Content-Length` says.
- `workers_dev` and `preview_urls` are off: the custom domain is the only way in.

### Accepted risks

- **Whoever has the code first within 15 minutes gets the notices.** The user sees the name and disconnects. There is no second proof.
- **Whoever reads the secret's file on the Mac** can send our fixed sentences to that chat, 60 a day. They learn nothing but the first name, in the first hour.
- **A replayed request** would repeat a sentence. Only TLS stands against it.
- **Somebody may send their own link to another person**, who then gets fixed sentences and three words until `/stop`. Three harmless words can still mislead: "urgent login lost" passes. They always stand after ", in".
- **Whoever takes the bot's token** can write anything to chats they know the id of, and read what is written to the bot. **Whoever takes the Cloudflare account** has the chats too. Neither can answer a request of an agent.
- **Chat ids are not encrypted by us.** D1 encrypts at rest with keys that Cloudflare manages. Telegram's terms (4.4) ask for data encrypted at rest and kept apart from the key; we take this to be met, which is our reading.
- **Deleted is not gone at once:** D1 can be set back 7 days on the free plan.
- **A flood can silence the notices until midnight UTC**, and every other Worker in the same Cloudflare account with them. New links alone can be used up by one person with many addresses. It costs no money on the free plan.
- **If D1 fails during `/stop`** there is no reply and Telegram does not repeat it. Send it again, or block the bot.
- **A message may be lost or late.** Telegram promises no delivery; the agents' own windows are what counts.

## By the owner's hand

Nobody else can do these, and no agent should see what is typed in them.

1. In BotFather: `/newbot`, with a name that does not contain "Telegram"; `/setjoingroups` to Disable; the address of the privacy policy. Two-step verification on that Telegram account.
2. In Cloudflare: 2FA. Decide the account and the domain: the limits of a day are for the whole account and the one free firewall rule for the whole domain, so if other Workers live there, a separate account with a domain of its own is better.
3. In `relay/`: `npx wrangler login`, then `npx wrangler d1 create notch-phone --jurisdiction eu`. Put the id of the database, the domain and the name of the bot into `wrangler.jsonc`. Then `npx wrangler d1 execute notch-phone --remote --file schema.sql` and `npx wrangler deploy` (wrangler 4.36 or newer).
4. `npx wrangler secret put BOT_TOKEN`: paste the token at the prompt. The same with `WEBHOOK_SECRET`, made by `openssl rand -hex 32`. **Never into a chat, a file, a command line or an agent's session.**
5. `scripts/phone-webhook.sh https://phone.<domain>` in a terminal of one's own. It asks for both without showing them, hands them to curl by its standard input and sets the webhook for messages alone.
6. In the dashboard, for the domain: "Always Use HTTPS", and one rate limiting rule: path begins with `/phone/`, 30 requests in 10 s for an address, block.
7. If the token was ever seen: `/token` in BotFather makes a new one, then 4 and 5 again. Links stay.
8. The page says "There is no account and no tracking": add what is sent when this is turned on. The privacy text names Telegram's cloud (no end-to-end encryption), Cloudflare (the address), what is stored, the 90 and the 7 days.

**If the bot does not answer `/help`:** the secret of the webhook is not the same in 4 and 5, or D1 fails. The relay tells nobody which, so set both anew.

## Tests

`node --test "relay/test/*.test.ts"` from the root, with Node 26, without a download. D1 is played by `node:sqlite` with the real `schema.sql`, Telegram by a stand-in; `phone-webhook.sh` runs against one on 127.0.0.1. `swift test --filter SpokenWordsTests` holds the voice's rule to the shared names.

## Known gaps

- **Only a real deployment shows:** that D1 takes the schema with its triggers and counts rows as worked out here, whether the rate limiting binding works on the free plan (its page does not say; without it take `ratelimits` out of `wrangler.jsonc`, and the firewall rule and the 500 a day stand alone), and that a sentence with a name shows nothing to tap in Telegram.

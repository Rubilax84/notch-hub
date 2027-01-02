# Notifications in Telegram

**Status: in the app from version 0.10.0, and the relay is deployed.** Its address is `phone` in `scripts/updates.conf`; an app built without one has no tab and runs none of this.

## What it does

An agent that waits for the user, or has stopped, is told on the phone while the user is away from the Mac. So are a build that has failed, a review that is asked of the user, and the start of an agent that envai has stopped. There is one Telegram bot for all users of Notch Hub. A Mac tells a relay of ours what kind of thing it is; the relay writes one of its own sentences, under a picture, to the chat that was linked with this Mac. One way only: nothing in the chat can answer a request, and the relay has no way to reach a Mac.

- **Connect.** The Mac asks for a link and shows it; it opens the bot with a code in it. Whoever presses Start there has connected the chat: "Connected to Notch Hub on a Mac. Not yours? Send /stop." A code works once and for 15 minutes. A chat can have 5 Macs; a sixth is refused, as a code that was used or is too old: "This link was used already or is too old, or this chat has five Macs."
- **Notifications.** A picture, and below it in bold what has happened: "Claude wants to run a command", "Claude has a question", "Codex has stopped with an error", "A build has failed", "A review is waiting for you", "envai has stopped the start of Claude". Below it, each on a line of its own and only if the user wants it sent, "Chat: Checkout tests" or else "Project: shop", and "Question: Which database should I use?". On the last line how many others there are. Never the command, a plan, a file, the title of a request, a branch, or what envai has found.
- **The picture** tells one kind from another before anything is read: a strip of a painting by Winslow Homer from the page ([site.md](site.md)), with the notch in it and "Waiting", "Question", "Plan ready", "Stopped", "Build failed", "Review", "Start stopped" or "Test" in the notch. There are eight, the same for everybody, and no name is ever in one. No emoji. If Telegram cannot get the picture, the words come without it.
- **The name of a session** is sent only if the user wants it, for it may tell what the conversation is about: the agent may have made it from what was said, or have taken the first message. It tells several agents in one project apart, which the folder does not, so it goes in place of the project. It stands on a line of its own, below our words in bold, for a session may be called anything, and nothing of it can be tapped ([the rule](#the-rule-for-the-name-of-a-session)). A session without a name of its own is called after its folder in the list; then the project is named, if that is wanted.
- **The name of a project** is sent only if the user wants it, and only if it is one to three plain words: the rule of the voice ([voice.md](voice.md)), and at most 4 digits altogether, for a phone may make a number of more. Otherwise the notice goes without it.
- **The question** is sent only if the user wants it. It is the agent's own text: what Claude asks at the end of a turn, or the first question of a card. It goes through the same rule as the name of a session, with 200 signs in place of 40, so nothing in it can be tapped and long numbers and keys become "…". Whatever else is in it is sent. The command that waits for leave, a plan and code are never sent: they are where passwords stand.
- **/stop** in the chat deletes all its links. Anything else that is written there gets a short help. Groups, edited messages and everything without a text get no answer.
- **Limits:** 10 s between two messages of a Mac, 60 a day, and the 60th says that it is the last. For all users together 20,000 messages and 5,000 new links a day, in UTC.

### In the settings

The tab "Notifications":

| | |
| --- | --- |
| Connect Telegram | Asks the relay for a link |
| Press Start in Telegram | "Open Telegram" opens the link on this Mac; the QR code of the same link is for a phone. "Cancel" gives the link up |
| Notifications in Telegram | Connected to whom, and the main switch. It is on once connected. Switched off, the chat stays connected |
| The line below it | When Telegram last took one, or what went wrong with the last. Never "delivered": nobody tells us that |
| Send Test Notification | Also while it is switched off |
| When an Agent Needs You, When an Agent Has Stopped | On |
| When a Build Fails or a Review Is Asked For | On. What is ready to merge, a conflict, changes requested and builds that pass are not told |
| When envai Stops a Start | On |
| Send Names of Sessions | Off |
| Send Names of Projects | Off. Where the session is named the project is not |
| Send Questions | Off. What an agent asks, in its own words |
| Disconnect | The hub forgets the chat at once, also offline |

If the chat was ended in Telegram, by `/stop` or by blocking the bot, the hub learns it with the next notification. It is then not connected and says why.

### When it is sent

Away is: the screen is locked, or there was no key, click or movement for 5 minutes. That is looked at when something is due, in the same moment in which it is sent.

| What | Sent |
| --- | --- |
| An agent waits, and the user is away | Once, 30 s after it began or after the screen was locked, whichever is later, if it still waits |
| An agent waits, and the user is there | Looked at again when the 5 minutes could be full, and 30 s after a lock |
| The same one goes on waiting | Never again, also after a new start of the app or a lost connection to its server. It is another one once it waits since another time, by 10 s or more: a server's clock is read anew with each connection |
| The same session waits again | Told again, for it may have been answered from afar by the agent's own means. After three the session rests for 10 minutes, after the next for 20, and from then on for 30: what comes sooner is looked at after its 30 s, kept back if nobody was at the Mac since, looked at again when the rest is over, and told if it still waits and the user is still away. So a session that waits again and again all day takes about 50 of the 60 messages that the relay allows a Mac. It begins anew once somebody was at the Mac, or after 20 minutes of calm beyond its last rest, and half an hour at least. No other session is held back by it |
| The same session asks another question than the last that was told | Told after its 30 s, without a rest: somebody has answered from afar, as from the Claude app on the phone. So are 20 in a row, then the rests begin. The same words again are no other question, and a wait for leave is none |
| An agent waited already when notifications were turned on | As if it had begun then |
| Claude has stopped while the user was away | Once, after 30 s, if it is still so and they are still away |
| The same session has stopped again for the same reason, as a loop does at its limit | Not before somebody was at the Mac again: there was input since it was told, and the screen was open. For another reason it is told |
| Claude has stopped while the user was there | Never |
| envai has stopped a start | Like an agent that waits. envai gives it up after 70 s, and then there is nothing more to tell |
| A build has failed, or a review was asked for, while the user was away | After 30 s, if it is still so and they are still away. The same one not again before somebody was at the Mac. Another commit that fails is another one, and so is a review that is asked for again, where the host tells when: GitHub does, GitLab does not |
| The same while the user was there | Never |
| There was a message of builds or reviews within the last hour | Kept, and told together with what else has come when the hour is over, if it is still so. Once somebody was at the Mac the hour is over, and what was kept until then is not told: they had it in the notch. So, while nobody comes to the Mac, these take about 24 of the 60 messages of a day at most. No agent and no start is held back, and their messages do not take along what is kept. What is kept and missing in an answer of its host is not told meanwhile, but it is not forgotten for 10 minutes: for so long the hub would not call it new |
| Several are due, or come within 10 s of the last | One message, about the first of these: an agent that waits, a start, an agent that has stopped, a build, a review. The others are counted: "And 2 more agents.", "And 2 more builds.", "And 2 more reviews.", and of different kinds "And 2 more." |
| The relay cannot be reached, refuses it or does not answer in 45 s | Given up. Nobody knows after a timeout whether it went out, so one may be lost and none comes twice |
| The Mac sleeps | Nothing. The time stands still meanwhile, so whoever opens the lid has the rest of the 30 s to unlock it. Keep Mac Awake ([keep-awake.md](keep-awake.md)) is the answer |

A card of a session and the word of the list that it waits are one thing. What the card said it waits with is kept after the card is gone, for as long as the same session goes on waiting. Who waits is waited for whether `Novelty` calls it new or not, for it forgets after ten minutes and counts as known what the phone was never told: `Told` remembers what the phone was told. What has stopped has to be new by `Novelty`, and so has a wait of which nobody tells when it began.

## How it is built: the Mac

| Part | Its one job |
| --- | --- |
| `PhoneWords` | What may be told: `PhoneFact` (what kind of thing, and as it has them the agent, the session, the project), `PhoneMessage` (one of them, and how many others), and what may be told of the name of a session (`SessionName`), of a question (`AskedQuestion`) and of a project (`PhoneName`). A fact describes itself by its kind alone, so nothing of these gets into a log |
| `AgentsFeature` (`PhoneFacts.swift`), `CodeFeature` (`PhoneRow.swift`), `QuarantineFeature` (`PhoneStart.swift`) | Fill the facts in, beside what may be said aloud. No other module does |
| `NotchShell` (`HubAudience`) | Tells whoever listens what is new and how it stands. The voice and this listen side by side, and neither knows of the other |
| `Presence` | Whether somebody is at the Mac: the lock and the last input. `MacQuiet` takes what a lock looks like from here |
| `Reaching` | When something is sent: `Watch` has the table above and knows no clock, `Item` whether one thing is still the same, missing or over, `Manner` which kind of thing is told how, `Told` what was told already and when it may be told again, `Reacher` has the one timer |
| `PhoneRelay` | The line to the relay (`PhoneLine`), and the file with the secret (`LinkKeeping`) |
| `App` (`Phone….swift`) | `PhoneConnection` connects and lets go, `PhoneSender` sends and knows what became of it, `PhoneDesk` turns all of it on and off, `PhoneChoices` has the switches, and the tab |

**From a session to the phone.** A module gives its `Happening` or `Attention` a `PhoneFact`. `NotchShell` tells its audience, `PhoneAudience` makes `Notice`s of it, `Watch` keeps them with the moment at which to look. When one is due `Reacher` asks `Presence`, and `PhoneSender` takes the names out that are not wanted, and sends. Nothing here knows how requests are answered.

**The name of a session** is the one in the list (`Session.title`). Each adapter gives the name of the folder where there is none, so a name that is the folder's is not one. A request does not tell it, so a card looks for its session in the list. It may change while the session waits: `Watch` keeps the newest that is known, and by another name it is still the same wait.

**The secret** comes with the link and stays in memory. It is written down only once the relay says that somebody has taken the link, so a hub that quits before leaves nothing on the Mac. It lies with the first name of that chat in `~/Library/Application Support/NotchHub/phone/link.json` (0600, in a folder of its own with 0700 that is left out of backups), and goes when the user disconnects. A file that makes no sense counts as none.

**While connecting** the relay is asked every 3 s, for 15 minutes at most and only while the tab is open. When the user leaves the tab or the window, or the time is up, it is asked once more: a chat that says "Connected" is then connected here too, and a link that nobody has taken is deleted. "Cancel" deletes it at once.

**The address** of the relay is `NotchPhoneRelay` in the Info.plist, from `phone` in `scripts/updates.conf`, https alone. For a trial `NOTCHHUB_PHONE=https://… scripts/build-app.sh <folder>`. `scripts/release.sh` looks whether the relay answers there before a version is given out ([release.md](release.md)).

## How it is built: the relay

`relay/` is a Cloudflare Worker in TypeScript with a D1 database. It has no dependency and no build step; wrangler bundles it. Node runs the same files for the tests. To try it in Cloudflare's own runtime: `wrangler dev --local --local-protocol https`, for over http it answers 404.

| File in `relay/src` | Its one job |
| --- | --- |
| `index.ts` | `fetch` and `scheduled`: puts the parts together |
| `relay.ts` | Which route answers; 503 when the store fails |
| `linkRoutes.ts`, `eventRoute.ts`, `chatRoute.ts` | The routes |
| `event.ts` | What a Mac may tell, and refusing everything else |
| `sentence.ts` | Everything the relay can write |
| `picture.ts` | Which picture stands above what. They are in `relay/public/phone/picture`, drawn by `scripts/phone-pictures.py` |
| `plainWords.ts`, `projectName.ts` | What of the name of a session and of a question, and which name of a project may stand in a notice |
| `links.ts`, `d1Links.ts` | The store: small interfaces for each route, and D1 behind them |
| `telegram.ts`, `botTelegram.ts` | Sending: the interface, and Telegram's Bot API behind it |
| `newLinkLimit.ts` | New links of one address, by Cloudflare's rate limiting, if it is there |
| `limits.ts` | Every number |
| `secrets.ts`, `body.ts`, `json.ts`, `answers.ts`, `time.ts` | Random words and hashes, reading at most so much, strict JSON, the form of an answer, the clock |

### Routes

JSON over HTTPS. `secret` is 43 signs of base64url (32 random bytes) in `Authorization: Bearer …`.

| Route | Checks, in order | Answers |
| --- | --- | --- |
| `POST /phone/link`, no body | address (5 in 60 s; of IPv6 its first 64 bits), no body, new links today | 200 `{"secret","url"}`; 400; 429 |
| `GET /phone/link` | secret | 200 `{"state":"waiting"}` or `{"state":"connected","name":"…"}`; 401. `name` is missing once it was deleted, and when Telegram sent none |
| `DELETE /phone/link` | – | 204, also when there was none |
| `POST /phone/event` | 1,536 bytes, shape, form of the secret; then all messages today, the link, 10 s, 60 a day | 200 sent; 400; 401 not linked; 410 the chat blocked the bot and the link is deleted; 429 `{"why":"soon"\|"day"\|"busy"}`; 502 Telegram did not take it |
| `POST /phone/telegram` | the secret of the webhook, 16 KB, private chat with a text | always 200; the reply stands in the body |

`GET /phone/picture/<name>.jpg` is answered by Cloudflare itself from `relay/public` (`assets` in `wrangler.jsonc`), for anybody and without the Worker, so it is no request of the plan. 503 is a failure of D1, 404 everything else, and whatever is asked over http. The webhook answers 200 even then, without a reply: Telegram would bring the same message again and again.

An event: `v` is 1; `kind` is `waits`, `failed` or `test` of an agent, or `build`, `review` or `start`; `agent` is `claude`, `codex` or `antigravity`, needed for the first three, optional for `start` and refused for `build` and `review`. Optional: `what` for `waits` (`command`, `edit`, `read`, `web`, `tool`, `question`, `plan`), `why` for `failed` (`limit`, `billing`, `signIn`), `more` (1 to 9 others), `rest` beside it (`builds`, `reviews`, or `others` for a mixture; without it they are agents), `chat` (the name of the session, for the first three alone), `question` (what it asks, beside `what` `question` alone), `project`. Of both the relay names the session. An unknown field or value is 400, so **a relay has to know a field before an app is given out that sends it**. Apps 0.10.0 and 0.10.1 know neither `chat` nor `rest` nor the last three kinds, and 0.11.1 does not know `question`.

### The rule for the name of a session

A question goes through it too, with other numbers: 600 signs are read and 200 stay.

One after the other, the same on the Mac and at the relay. Signs are counted as Unicode scalars, which are the code points of JavaScript, and what has been through it once comes out of it the same.

1. Of more than 200 signs the first 200 are read, without the word that is cut through there.
2. Letters, marks and digits of any script, spaces and `. , ; ! ? ' ’ ( ) - – — & % + …` stay, and the colon of a time such as 10:30. All else becomes a space: line breaks, what is not seen or turns the direction, quotes, emoji, `@ # / : _ *` and so on. So does an apostrophe that is not inside of a word, a mark on nothing, and the fifth mark on one letter.
3. A word of more than 24 signs, or one in which letters and digits take turns as in a key, becomes "…". Words that hyphens join count one by one, as in fix-login-redirect-on-safari, but not with a digit among them.
4. A dot stays at the end of a word and in the number of a version of two or three parts, such as 0.10.1, and in two or three single letters, Latin or Cyrillic, such as "e.g." and "т.д.". So there is no domain, for none ends with one letter, and no address, which has four.
5. Five digits in a row become "…", and seven with nothing but spaces, dots, colons, dashes, brackets or a plus between them, for a phone may take those for a telephone number. A whole date, 2026-12-24, goes with them. Two years from 1900 to 2099 that a dash joins, 2026-2027, stay if no other digit and no plus is near.
6. What is longer than 40 signs ends at a word or at one of its hyphens, with "…". Without a letter in it there is no name.

The list spells out what is not seen, or passes for another sign, by its number (`⟨U+2013⟩`). Before the rule the Mac takes each for the sign it is.

### What must stay so

- **A limit is checked and counted by one statement**, so two at once cannot both pass. The triggers in `schema.sql` count the day for all users inside of that same statement.
- **Counted before it is sent.** A message that Telegram did not take is counted all the same.
- **Words without a picture only after a 400.** Telegram takes a picture by its address on the relay (`sendPhoto`), once, and remembers it. 400 says that nothing was sent, as when it could not get the picture: then the same words go as a message. After anything else, no answer among it, nobody knows, and nothing is sent again. Both have the 7 s of one try between them.
- **A picture that is changed gets another name,** in `picture.ts` and in the script: Telegram keeps what it has under the old one.
- **In the first minute after a deployment** a new picture may be missing for a moment (404, seen on 2027-01-02, gone within a minute). The words come without it then.
- **Bold is told by its length** (`entities`), never by signs in the text (`parse_mode`), so a name cannot bring any form with it.
- **Never sent twice.** Only when Telegram itself says "later" (429), in at most 30 s, it is tried once more, and only if the link is still there: `/stop` may have come meanwhile. Up to 10 s more are waited, by chance, for Telegram takes about 30 messages a second of all Macs together, and those it has sent away at one moment would be back at one moment. With the 10 s it is 30 s at most. The Mac does not repeat anything. Two tries of 7 s and the 30 s stay under the 45 s the Mac waits.
- **The rule for the name of a session is in two places**, `PlainWords` and `plainWords.ts`. Both are held to `relay/test/sessionNames.json` and, for questions, `relay/test/questions.json`. The relay never trusts the Mac with it.
- **The rule for names of projects is in two places**, `SpokenName` and `projectName.ts`. Both are held to `relay/test/names.json`. There `words` is what may be sent and `aloud` what the voice may say of a name that only has too many digits.

- **On the Mac the secret is in no log, error, description, command line or preference.** `PhoneSecret` describes itself as "a secret", and failures carry no text.
- **Whatever the relay answers that is not in the table above is a failure.** The link it gives is opened on the Mac, so only `https://t.me/<name>?start=<code>` is taken for one.
- **One timer, one request, in order.** The next is due 10 s after the answer to the last, for the relay counts from when it has counted.

## Performance

### On the Mac

**While it is off or not connected** nobody listens to the hub for it, no notice of macOS is waited for, no timer runs and nothing is asked. In an app without an address not even its parts are made. The facts are there all the same: an agent, a folder or the path of a project, and the name of the session as the list has it. What may be sent of those is found out only when it is sent.

**No other questions are put to GitHub, GitLab or envai for it:** it tells what the hub shows anyhow. But while it tells of builds, GitHub and GitLab go on being asked with the display asleep: one program for each login every 5 minutes, or every minute while a build of the user runs.

**While it is on** it hears each change of the hub and one notice of macOS, the lock. A timer runs only while an agent waits that was not told yet: 30 s, with the user there one in 5 minutes, and one for what is left of the rest of a session that waits again. For what is missing in an answer of its host none runs. Changes that say nothing of who waits do not touch it. The Mac is asked only when something is due, when something has stopped, and at a lock while anything told is remembered: input takes 0.1 µs, the lock 0.07 ms. macOS makes the timers of an app late that nobody sees (App Nap), so it is asked not to while it waits 30 s or less and for the request, and what is waited for longer may come somewhat later; the Mac may go to sleep all the same. A notification is one request of some hundred bytes.

### At the relay

Counted by a test ("what each route costs"): statements, each one round trip to D1, and changed rows. The rows of D1's bill are worked out from that by its rule that an entry of an index counts as a row; those read were counted by D1 in `wrangler dev`, which counts no entry of an index for a row that is deleted.

| Route | Statements | Rows changed | Rows written, with indexes | Rows read, about |
| --- | --- | --- | --- | --- |
| New link | 1 | 2 | 3 | 4 |
| State | 1 | 0 | 0 | 1 |
| Event, sent | 1 | 2 | 2 | 4 |
| Event, refused by a limit or an unknown secret | 2 | 0 | 0 | 5 |
| Event, sent at the second try | 2 | 2 | 2 | 5 |
| Event, the chat blocked the bot | 2 | 3 | 5 | 5 |
| `/start` with a code | 1 | 1 | 3 | 2, and the links of the chat (5 at most) |
| `/stop`, disconnecting | 1 | 1 for each link | 3 for each link | 1 for each link |
| Wrong body, secret of a wrong form, help, odd updates | 0 | 0 | 0 | 0 |
| The cleaning, once an hour | 2 | what it cleans | | twice all links |

No route reads a whole table; the cleaning does, so a day of it costs 48 times all links. The free plan has 5 million rows read, 100,000 rows written and 100,000 requests a day, the last for the whole account. At the ceiling of 20,000 messages that is 40,000 rows written and 80,000 read, and 5,000 links that nobody takes are 30,000 more written, with their cleaning. That leaves the cleaning room for about 100,000 links; with so many it takes 30 ms of D1. Beyond a limit requests fail; nobody is billed without the paid plan.

## Security

What Telegram takes from the relay for a notice is a picture that is the same for everybody, by an address with nothing in it about the user.

What is kept: for a link, SHA-256 of its secret and of its unused code, the id of the chat, times and counts; the first name in Telegram until the cleaning after the link is 15 minutes old; two numbers for each day. A link nobody took goes after 15 minutes, one without a message for 90 days goes too. Not kept: what was sent, names of sessions and projects, questions, addresses. Nothing is logged: `observability` is off and the code writes no line.

Kept on the Mac: the secret and the first name of the chat in the file above; in the preferences eight switches, the time of the last message, and, until notifications are turned off, digests of the last 200 sessions whose wait was told, with when it began and was told and a digest of what was asked, of the last 200 stops, builds and reviews that were told, with when, and when there was a message of builds or reviews last. The relay learns the address of the Mac with each request, as any server does, and nothing of macOS or the user's languages: both headers are fixed.

- No text of a stranger reaches a chat but for a name and a question: an event has fixed values, the name of a project passes only as letters, digits and spaces, and that of a session by [its rule](#the-rule-for-the-name-of-a-session), each on a line of its own behind a word of ours.
- No name of a session is in a log, an error or a preference, here or at the relay.
- The webhook believes only whoever has `WEBHOOK_SECRET`, compared in constant time, and nobody when it is not set.
- The bot's token is a part of Telegram's address. So errors of that request are never passed on, and redirects are not followed.
- The Mac follows no redirection, so the secret goes to the one address and nowhere else, and keeps no cookie and no cache. The first name of a chat is a stranger's text: it is cut at 64 signs and shown with everything hidden in it spelled out.
- Bodies are read up to their limit and no further, whatever `Content-Length` says. So does the Mac with an answer: 4 KB, and what is longer or breaks off counts as empty. What the status says is so all the same.
- `workers_dev` and `preview_urls` are off: the custom domain is the only way in.

### Accepted risks

- **Whoever has the code first within 15 minutes gets the notices.** The user sees the name and disconnects. There is no second proof.
- **Whoever reads the secret's file on the Mac** can send our fixed sentences to that chat, 60 a day, and up to 200 signs of their own in each. They learn nothing but the first name, in the first hour.
- **A replayed request** would repeat a sentence. Only TLS stands against it.
- **Somebody may send their own link to another person**, who then gets fixed sentences, and in them a name and a question of up to 200 signs, until `/stop`. Nothing in them can be tapped. Three harmless words can still mislead: "urgent login lost" passes. They always stand behind "Chat:", "Project:" or "Question:".
- **The name of a session may say anything in up to 40 signs,** also what is nobody's business or is made to mislead. Whoever turns it on is told so, and "Chat:" shows whose words these are. The same is so of a question, in up to 200 signs. Telegram keeps it, as it keeps every message.
- **Whoever takes the bot's token** can write anything to chats they know the id of, and read what is written to the bot. **Whoever takes the Cloudflare account** has the chats too. Neither can answer a request of an agent.
- **Chat ids are not encrypted by us.** D1 encrypts at rest with keys that Cloudflare manages. Telegram's terms (4.4) ask for data encrypted at rest and kept apart from the key; we take this to be met, which is our reading.
- **Deleted is not gone at once:** D1 can be set back 7 days on the free plan.
- **A flood can silence the notices until midnight UTC**, and every other Worker in the same Cloudflare account with them. New links alone: one address gets 5 a minute, so it needs 17 hours for the 5,000, and somebody with many addresses less. Messages alone: 60 for each link and 5 links in a chat, so one person with one account of Telegram needs half a day for the 20,000. Requests alone are the cheapest, and only the firewall rule below stands against them. It costs no money on the free plan.
- **If D1 fails during `/stop`** there is no reply and Telegram does not repeat it. Send it again, or block the bot.
- **A hub that quits while it connects, or has no network when the link is given up,** leaves a link that can still be taken, for 15 minutes. Whoever takes it is told "Connected", and nothing ever comes; `/stop` ends it.
- **A message may be lost or late.** Telegram promises no delivery; the agents' own windows are what counts.

## By the owner's hand

Nobody else can do these, and no agent should see what is typed in them.

1. In BotFather: `/newbot`, with a name that does not contain "Telegram"; `/setjoingroups` to Disable; the address of the privacy policy. Two-step verification on that Telegram account.
2. In Cloudflare: 2FA. Decide the account and the domain: the limits of a day are for the whole account and the one free firewall rule for the whole domain, so if other Workers live there, a separate account with a domain of its own is better.
3. In `relay/`: `npx wrangler login`, then `npx wrangler d1 create notch-phone --jurisdiction eu`. Put the id of the database, the domain and the name of the bot into `wrangler.jsonc`. Then `npx wrangler d1 execute notch-phone --remote --file schema.sql` and `npx wrangler deploy` (wrangler 4.36 or newer).
4. Open Workers in the dashboard once: that makes the account's `workers.dev` name, without which Cloudflare takes no schedule, and the hourly cleaning never runs. Then `npx wrangler deploy` again.
5. `scripts/phone-secrets.sh https://phone.<domain> relay/wrangler.jsonc` in a terminal of one's own. It asks for the bot's token without showing it, makes the secret of the webhook, gives both to the Worker and sets the webhook for messages alone (`scripts/phone-webhook.sh`, which can be run by itself as well). **The token never goes into a chat, a file, a command line or an agent's session.**
6. In the dashboard, for the domain: "Always Use HTTPS" (the relay itself answers 404 over http, but by then a secret has been sent in the clear), and one rate limiting rule: path begins with `/phone/`, 30 requests in 10 s for an address, block.
7. If the token was ever seen: `/token` in BotFather makes a new one, then 5 again. Links stay.
8. Put `https://phone.<domain>` into `phone` in `scripts/updates.conf`. From then on apps are built with the tab, and a release is refused while the relay does not answer there.
9. The page says "There is no account and no tracking": add what is sent when this is turned on. The privacy text names Telegram's cloud (no end-to-end encryption), Cloudflare (the address), what is stored, the 90 and the 7 days.

**If the bot does not answer `/help`:** the secret of the webhook is not what Telegram has, or D1 fails. The relay tells nobody which: run 5 again.

## Tests

`swift test --filter 'PhoneWordsTests|PresenceTests|ReachingTests|PhoneRelayTests|AppPhoneTests|PhoneFactsTests|PhoneRowTests|QuarantineFeatureTests'` for the Mac, with time in the hand of the test. `PhoneRelayTests` asks a small server on 127.0.0.1, and in `RelayTrialTests` the relay's own code, which Node 24 or newer runs there with a Telegram that is none (`relay/test/support/server.ts`); without Node these are skipped. `NOTCH_PICTURES=<folder> swift test --filter PhoneDeskTests` draws the tab in each state.

`node --test "relay/test/*.test.ts"` from the root, with Node 26, without a download. D1 is played by `node:sqlite` with the real `schema.sql`, Telegram by a stand-in; `phone-webhook.sh` runs against one on 127.0.0.1. `SpokenWordsTests` and `PhoneWordsTests` hold the Mac's rules to the shared names of projects, and `PhoneWordsTests` to those of sessions.

## Known gaps

- **"Stopped" is known of Codex on a server only from helper 8 on.** What Codex asks in the conversation, and its questions about the network alone and about tools of an MCP server, show as waiting for 20 s at most and so are never sent.
- **A failed build is known up to 5 minutes late,** or one while a build of the user runs, for the hub asks GitHub and GitLab no more often ([code-hosts.md](code-hosts.md)). While notifications of builds are on it asks with the display asleep too. A Mac that sleeps asks nobody.
- **A turn of Claude that something else than the user has broken off** is "Stopped" in the hub and not told here: the relay has no word for it, and would say that there was an error.
- **A stopped start is told only in a narrow time:** 30 s after it came, and envai gives up after 70 s. Whoever gets the message can seldom be back in time, and learns why the agent did not start.
- Of several requests behind one card only that their sessions wait is known.
- A build or a review that is kept for the hour is lost when the app is started anew meanwhile: what is kept is in memory alone, and the hub does not call it new again.
- A visit to an open screen that is not locked after it ends the rest of a session only if something is due during it, or the session waits again after it. Otherwise it is found out when the rest is over, half an hour later at most.
- Two years such as 2026-2027 in the name of a session could be a telephone number of eight digits.
- What had stopped before the hub was started anew, or before the connection to its server was lost, and was not told of then, is not told of after either.
- A session that goes in and out of waiting all the time is told of six times an hour, and can use up the 60 of a day for all others.
- A question that Claude asks at the end of a turn and a wait for leave are two things, also in one session: one may be told while the other rests.
- Whoever moves the mouse of a locked Mac and goes again has not been there. Whether the time since the last input stands still while the Mac sleeps, as the clock of `Watch` does, was not seen; a lock tells of a person all the same.
- A name of a session in a script without spaces, such as Chinese, counts as one word: with more than 24 signs it is left out.
- A session that is called just as its folder counts as one without a name. What an agent makes up by itself, such as the folder's name with something added, counts as a name.
- Another user's session in front is not taken for being away until 5 minutes have gone without input.
- **Only a locked Mac shows** that macOS tells of the lock as it is expected here. Without that notice the user is looked for when something is due, and then up to 5 minutes later.
- **Only a real deployment shows:** that D1 takes the schema with its triggers and counts rows as worked out here, whether the rate limiting binding works on the free plan (its page does not say; without it take `ratelimits` out of `wrangler.jsonc`, and the firewall rule and the 5,000 a day stand alone), that a notice with a name, of a project or of a session, shows nothing to tap in Telegram. Seen there on 2027-01-02: the picture, a name and a question, none of them to tap.

# Connecting Claude and Codex

Status: built.

## What it does

The requests of Claude Code and Codex come to the notch only when each has the hub's plugin. This puts it there by a click instead of a command in Terminal.

- **In the open hub:** for each of the two a line, "Connect Claude" or "Connect Codex", with the button "Connect", as long as no login of it is connected. The cross beside it ends the offer for good. A click beside the button opens a page that says what it does (for Claude: requests, questions and plans) and what it changes, for Codex also that some requests can only be answered there, with "Don’t Offer Again", which does the same. Afterwards the line says "Claude is connected", what is still to be done, and "Its sessions show here while they run", until the hub is closed: without a session the hub has nothing of the agent. If it fails, it says so and can be tried again.
- **In the closed notch:** a quiet sign until the hub has been opened once after the start, so that a new user finds the offer.
- **In the settings, under Sessions:** a switch for each login, at any time. On means connected. Turning one off also ends the offer, turning it on takes that back. What has to be done once is said only when it was connected since the app was started; later the line is "Connected. No session is running." where the agent has none on this Mac, else "Connected.", for Codex with "If nothing comes, trust the hook in Codex.", because the hub cannot see that. Where nothing can come it says so: "Connected, but answering is off." or "Connected, but Sessions is off."
- **Without a login to show** the settings say why, one line for each agent: the app stands where it does not stay, as on a disk image ("Move Notch Hub to Applications to connect agents."), the program was not found, nobody has used it yet, or it did not answer. One that is not there, or not used, has its line only where there is no other agent.
- **A failure** is said until it is tried again, or a look finds it as it was wanted, because somebody has done it by hand.
- **An earlier plugin:** where a login has the plugin of an earlier hub, the line says "Update Codex Connection" with the button "Update", and so does the row in the settings. It counts as connected there: the switch stands on. One click brings all such logins of the agent up to date. It is offered also where the offer to connect was refused, and has no cross: whoever does not want it turns the switch off. In the hub and in the settings what is put into an agent is called a connection, because "Plugins" there are the parts of the hub.
- **Not offered:** without the agent, a login with no session in the last 30 days (the same rule as for its [limits](limits.md)), without the plugin beside the app, with "Sessions" or "Answer Requests from the Notch" off, or once a login is connected: whoever has several has chosen.

It works in sessions started afterwards. Only the usual login is connected from the hub, the others in the settings.

**Codex asks once more:** at its next start it says that a hook is new, and the user has to choose to trust it. Until then it does not run it. The hub cannot see whether that was done.

## How it is built

`LinkFeature` (offer, tile, page) and the settings know only the port `AgentLink`. `ClaudeLink` answers it with Claude Code's own commands: `plugin list --json`, `plugin marketplace add`, `plugin install`, `plugin update`, `plugin uninstall`, `plugin marketplace remove`. `CodexLink` does the same by `codex plugin list --json --marketplace notch-hub-local`, `marketplace add`, `add`, `remove` and `marketplace remove`. `AgentConnection` in `App` holds what belongs to one agent: its words, its store, and the name under which a "no" is remembered. `LoginFace` makes the line of a login, `AbsenceLines` those for agents without one. A further agent is one more entry there. `ClaudeProgram` starts Claude for a login, for this and for the limits.

- **The hub never writes or reads the settings of either.** Each does it itself, by its commands, and tells how it stands.
- **Connected** means: on for the whole login, without an error, and of the version that lies beside this app. A command that ended well is no proof; the list is asked again afterwards.
- **Where the plugin lies:** Claude Code 2.1.358 reads it in place, from the folder of the app. A new version of the app needs nothing more. A Claude that keeps a copy is told to update it. When the app has moved, or its folder is gone, it is offered again, and connecting leads the old catalogue to the new place.
- **Codex keeps a copy** and is told to take a newer one, which then has to be trusted anew. Where it knows the catalogue from another folder, that is taken out first. With a certificate the plugin changes only when the hook does; without one, with every build.
- **Each has a program of its own,** `notch-hook-claude` and `notch-hook`, both called `notch-hook` in the plugin. Codex has its user trust the bytes of its plugin, so whatever is changed for Claude must not touch them. The source is one: `Sources/ClaudeHook/HookRun.swift` is a link to that of `Sources/Hook`, and what only Claude's does stands under `TELLS_PATIENCE`. `HookTimesTests` fails when anything that makes up Codex's plugin changes, `Transport` included: who means that puts the new value there, and says in the news that Codex will ask.
- **Only folders with Claude's `.claude.json` count as logins.** Claude would make any other folder its own by being asked about it.
- **Codex is asked for the hub's own catalogue only.** For a list of all plugins Codex 0.180 asks its server when somebody is signed in. On 2026-12-28 that did not answer for minutes, and the hub took it that there was no Codex.
- One change at a time for each login. A look that began before a change does not undo it.

## A turn that was stopped

Claude's plugin has a second hook, `StopFailure`: Claude runs it when a turn has ended by an error of the API, a limit or a sign-in, after its own tries, and not for Esc. It is the same program with `--stopped`, and on a server `notch-remote hook --stopped`.

- **What is sent:** the id of the session, and Claude's one word for the error, only if it is made of small letters, digits and `_`, 40 at most. All else is cut off in the hook program, above all `last_assistant_message` and `error_details`. The hub shows only words of its own list ([design.md](design.md)).
- **A helper of the session** (`agent_id`) that failed is not told of: the session goes on.
- **It never holds up Claude,** which does not wait for this hook, and it prints nothing. It is over once the app has read it, after 0.3 s if the app hangs, and at once where nobody listens.
- **An app of before** (0.6.0 or earlier) refuses it without a word: a request comes in an `Envelope`, and this does not. So it cannot become a card.
- **A plugin of before** has no such hook: a stopped turn is "Done", as it was. In a session that began before the update too, since Claude reads the hooks once for a session. The version of the plugin is a digest of its files, this line among them, so the connection counts as outdated by itself.

## A turn that was broken off

Claude's file says "idle" after Esc as after a turn that came to its end. Another hook in the plugin, `Interrupt`, tells them apart: the same program with `--interrupted`, on a server `notch-remote hook --interrupted`, from helper 9 on.

- **What is sent:** the id of the session, and whether the user did it: `{"interrupted_in":"…","by":"user"}` or `"by":"other"`. Only Claude's very word "user" counts as the user; "session" (another session), "system" (a hook, a plugin, a check of permissions) and any word we do not know are "other". The reason, and where it came from, stay in the hook program. Of a helper of the session (`agent_id`) nothing is sent.
- **Broken off by the user** it leaves nothing: no "Done", no light, no voice, and a question it had asked goes with it. The session only rests, also after a new start of the app.
- **Broken off by anything else** it is "Stopped", with "It was interrupted", in the list, by the light and by the voice. The phone is told nothing: the relay has no word for it and would say that there was an error.
- **As with a turn that was stopped** it holds nothing up, prints nothing, and is over at once where nobody listens. The id has another name than there, so an app or a hub of before takes it for nothing (tried with 0.12.1). With a plugin of before, and in a session that began before the update, such a turn is "Done", as it was.
- **A Claude that does not know the event** leaves it out and runs the other hooks. Tried with 2.1.358 and an invented event; 2.1.336 to 2.1.355 have the same words in them, older ones were not looked at.

Seen with Claude Code 2.1.358 on 2027-01-02, in a terminal and started as an app starts it: Esc and Ctrl+C while it answers or a tool runs, Esc and "No" at a permission, and the stop of an app each bring `Interrupt` alone, 0.02 to 0.1 s after the file says that the turn is over. No `Stop` and no `StopFailure` comes with it. Two cases bring none, as documented: "send now" for a message that waits, where the next turn begins at once, and a Claude that ends. Print mode brings none either. That another session breaks a turn off is known from Claude's own text alone.

## A question at the end of a turn

The Claude app has a tool of its own, `mcp__ccd_turn__wrap_up`, by which Claude ends a turn with a recap and often a question with buttons ("What next?"). For Claude the turn is over then, so its files say no more than "idle". A further hook in the plugin on this Mac, `PostToolUse` for this one tool, is the same program with `--asked`.

- **What is sent:** the id of the session and the question, 300 characters at most. The recap, the answers it offers and what the tool said stay in the hook program. A turn that ends without a question sends nothing.
- **It is not answered from here:** the app has no known way to be told an answer. So the hub shows the question and leads to the session, and does not show the answers: what cannot be chosen is only in the way.
- **As with a turn that was stopped** it holds nothing up for longer than 0.3 s, prints nothing, and an app or a plugin of before knows nothing of it. A session that began before the update goes on without it.
- **The tool is in no public documentation** (seen in Claude Code 2.1.358). If it changes, the session is "Done" as before.
- **Not on servers:** the helper there has no such hook.

## How a session works

Two more hooks, `UserPromptSubmit` and `Stop`, run at each word of the user and at the end of each turn: the same program with `--mode`, on a server `notch-remote hook --mode`. By them the card of a plan knows in which mode the session worked before ([questions.md](questions.md#what-claude-is-told)).

- **What is sent:** the id of the session and Claude's one word for the mode, letters only, 40 at most. The prompt and the last answer, which Claude hands to these hooks as well, stay in the hook program. Of planning itself and of a helper of the session nothing is sent.
- **It prints nothing:** what `UserPromptSubmit` prints would be told to Claude.
- **Claude waits for `UserPromptSubmit`.** It takes some hundredths of a second, 0.3 s at most where the app hangs, and nothing where nobody listens.
- **The hub reads a word of its hooks once,** and only one of at most 8 KiB with the id of a session as a hook passes it on: letters, digits, `_` and `-`, 100 at most. Claude has UUIDs. That goes for turns that were stopped or broken off and questions at their end too. A request with another id is shown all the same.
- **An app of before** refuses it without a word, as it does a turn that was stopped. A hub of before that is told of it by a newer helper takes it for nothing.
- **On a server** it comes in the same message `E`; what is known of the sessions there is forgotten when the connection ends, for they may be changed meanwhile.

## Cost and safety

- One look for each login at the start of the app and whenever the settings window is turned to: about 0.3 s of a program each, one after another, nothing over the network. Connecting takes about a second. No timer.
- Nothing is changed without a click. The plugin only brings requests to the notch, that a turn was stopped or broken off, how a session works, and what it has asked at its end; what may be answered there is the matter of [architecture.md](architecture.md).
- The plugin is run by Claude from the app's folder. Whoever may write there could change it; that is anybody with the rights of the user, who may change Claude's settings as well. In the app that others get it lies inside, under the signature of the app.

## Known gaps

- Somebody who has only the desktop app of an agent reads that its program was not found, though its sessions are in the list.
- An agent that is installed, or used again, while the hub runs is offered at the next start, or once the settings are opened.
- Codex: only its usual folder, `~/.codex`.
- A login managed by a company may refuse plugins. Then connecting fails, and the hub cannot say why.

## Tests

`swift test --filter 'ClaudeLinkTests|CodexLinkTests|LinkFeatureTests'`: scripts stand in for both. `NOTCH_LIVE=<folder of build-app.sh> swift test --filter 'LiveClaudeLink|LiveCodexLink'` does it with the real ones, in settings folders of its own.

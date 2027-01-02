# Built-in integrations

Status: built for Claude; the sessions of Codex and Antigravity are built, and so is answering Codex.

An integration built into the hub knows its app deeply. For Claude: live sessions of every profile, requests answered from the notch, a click that opens the session. When to build one in, and when an outside program should come as a client, is in [clients.md](clients.md).

## Its place in the code

| Part | For Claude | Knows |
| --- | --- | --- |
| Adapter | `ClaudeAdapter`, `notch-hook` | Folders, formats, links and the hook of the app |
| Rules | `Core` | Sessions and requests, no app by name |
| Screen | `AgentsFeature` | Sessions and requests, no app by name |
| Shell | `NotchShell` | Neither agents nor apps |

Deep does not mean tangled: all knowledge of Claude is in its adapter. Codex and Antigravity become two more adapters and share the rules and the screen. `App` names the built-in ones.

## The rule

**No app is required.** The hub starts, works and looks right with none of them. An app may appear, disappear, break or be updated while the hub runs; nobody restarts anything, and one broken integration never touches another.

## What an integration tells the hub

| It finds | It tells the hub | In the notch |
| --- | --- | --- |
| The app is not on this Mac | Nothing | Nothing, no error |
| The app is there, nothing is running | Nothing | Nothing |
| Something to show | Its sessions or requests | Those |
| The app is there but cannot be read, or not all of it | That it is failing, and why, with what it could read | One quiet line in the open list, never in the closed notch, and the rest of the list |

Absent is normal, failing is not. An empty list must never stand for "could not read".

## Behaviour

1. **The app appears:** the integration begins to report. No restart.
2. **It disappears:** what it showed goes at once, and the open requests of its sessions are released, so that the app's own dialog decides. The same goes for a session that can no longer be read.
3. **It fails:** the integration tries again when something changes (a file, something in the home folder), with a growing pause from 0.25 s to 8 s. No timer runs while nothing changes.
4. **Its format changes:** all entries unreadable while its processes run means failing; some of them means the rest are shown. A file older than the process with its id was left by an earlier one and says nothing.

For Claude: a watch on the home folder itself, not on what is inside it, notices `~/.claude` and new `~/.claude-<profile>` folders. No event tells that a closed config folder has been opened; the next change in the home folder's list of files has it tried again. The hook works the other way round and already keeps the promise: with the hub closed, removed or frozen it prints nothing, and Claude asks as usual.

Names of sessions, folders, profiles and tools can hold any character. A source hands them on as `visibleInLine` and texts as `visible` (`VisibleText`); `Session.folder` stays the real path, and the screen spells its name out.

Finding an app never turns on answering. The hook is installed only when the user says so, for each config folder. How they say so: [connect.md](connect.md).

## Contract

```swift
// Core: what a source may say
enum SourceReport: Sendable { case nothing, sessions([Session]), failing(FailureReason, showing: [Session]) }
enum FailureReason: Sendable { case noAccess, unreadable }
```

`SessionSource` yields reports in place of bare lists. `failing` carries what could be read all the same: with one profile closed, the others stay in the list. A session is known by its source and its own id together (`SessionID`).

## Tests

No integrations at all; Claude absent, then installed, then removed while the hub runs; a new profile; an unreadable folder; one failing beside one working; a removal with a request open; an app that keeps crashing does not raise the load.

## Codex and Antigravity: their sessions

Both are only read, from files of their own. Nothing is installed in them, nothing in their settings changes, and nobody is asked. Tried on 2026-12-28 with Codex 0.180.0 and Antigravity CLI 1.6.4, and on 2027-01-02 with the same Codex and Antigravity CLI 1.6.7; neither format is documented.

| | Codex | Antigravity |
| --- | --- | --- |
| A session is alive | A running `codex` holds its `~/.codex/sessions/<day>/rollout-*.jsonl` open | A running `agy` holds `~/.gemini/antigravity-cli/presence/<id>.lock` open |
| Works, rests | The last `task_started`, `task_complete` or `turn_aborted` in that file | `status` in `conversation_summaries.db`; a turn that is over with something still running counts as work. The CLI tidies the log of that database (`-wal`) away while it runs, and then SQLite opens it for a reader only as a file that does not change (`immutable`) |
| Waits for the user | Not in the file. [Its hook tells](#answering-codex), where it is connected | `has_waiting_steps` |
| Stopped by an error | The line `task_complete` has the kind of the error, [see below](#a-turn-of-codex-that-an-error-has-ended) | The reason in the conversation's own file, [see below](#a-turn-of-antigravity-that-an-error-has-ended) |
| Name | The title in `session_index.jsonl`, or the folder | The title in the list, or the folder |
| Background | Whatever was not begun in a terminal or an editor: `codex exec`, a subagent. Codex's own reviewer has a session too (`{"subagent":{"other":"guardian"}}`): it is left out altogether, also where the background is shown. A helper before the eighth on a server still tells of it | `agy -p`, and a conversation with a parent |
| A click | [Its tab in iTerm, Terminal, Ghostty or Warp](open-session.md), or the app the process runs in | The same |

- **When it is looked at:** at a write into one of these files, when a process ends, when something changes in the folder; at most every 0.5 s, and never without a reason. macOS tells of a folder's file only when it is closed, and both apps keep theirs open, so the open ones are watched each by itself. A look takes 0.6 to 2.4 ms; a minute with a turn of each cost 0.08 s of processor.
- **What is not read:** what was said. A rollout holds the conversation, so of each line only the first 256 bytes are looked at, for its kind and time. It is read piece by piece, so that a long session takes no more memory than a short one. Its kind is told by its bytes, and only of the time and kind of a line that matters a text is made: 200 MB take 0.02 to 0.09 s of the processor, more with many short lines. Of the line that ends a turn by an error the last 512 bytes are read as well, [see below](#a-turn-of-codex-that-an-error-has-ended). The list of Antigravity is asked for eight columns by the id of the conversation, never for the preview. Of a conversation's own file two rows are read when its turn ends, as told below.
- **The list of Antigravity** is opened to read, asked and closed at once. Held open it would keep the CLI from tidying it up. When it is locked, what was known stays and it is tried again. A row that says "running" with nobody holding its lock was left by a crash and does not count. Nobody here tries the lock.
- **Never a client of Codex's service** (`codex app-server`, in which its terminals run their sessions). It would tell of approvals too, but the first client to greet it gives it its own name, and the user's sessions then carry the name of the hub. A terminal started with settings of its own does not use the service anyway.
- **What the service leaves behind:** it holds a session for some time after its terminal has been closed, and does not tell. With no Codex in any terminal, its resting sessions are left out. With another one open, such a session stays in the list until the service lets go of it.
- **Which terminal:** for a session in the service it is known only when there is just one. With more it cannot be found, and the session is no button.
- **A turn cut off with its process** has no end in the file. A turn older than the process is over.
- **On a server** the same rules hold for Codex, by what a helper there tells of the files ([remote-sessions.md](remote-sessions.md)).
- **Their sessions go past the broker.** It takes each list it is given for all sessions there are, and one without Claude's would end Claude's requests.
- A file must be an ordinary one of this user, and links are not followed. The most a forged file can do is a wrong row.
- With sessions of more than one app in the list, each row names its app beside the project.

Not tried: the apps for the desktop and the editors of both, a profile of Codex in another folder (it is found when it runs, but its writes in new files are noticed late).

### A turn of Codex that an error has ended

It is "Stopped" in the list, with its reason, spoken and sent to the phone as one of Claude is. Nothing has to be connected for it. On a server it is told from helper 8 on ([remote-sessions.md](remote-sessions.md#the-sessions-of-codex)); with an earlier one such a turn is "Done".

- **Where it stands:** in the line that says that the turn is over (`task_complete`), as `codex_error_info`. A turn that came to its end has none, and one that the user has broken off has another line (`turn_aborted`). Seen on 2027-01-02 with Codex 0.180.0 and a stand-in model that answered with 429, 500 and 401.
- **Why:** `usage_limit_exceeded`, `rate_limit_exceeded` or the number 429 is a limit, `unauthorized` or 401 a sign-in, 402 billing, anything else an error without a reason. The words of the error are never looked at.
- **What is read of it:** its last 512 bytes, by the place that is known from reading the file. The last words of the agent and those of the error stand before the kind, as long as they may be. A part of them may fall within those bytes: nothing of it is kept, and it cannot be taken for the kind, since within a text every quotation mark has a backslash before it.
- **When it is read:** once for each end that comes after the first look at the session, also of a turn that fits between two looks. When it cannot be read, the turn is "Done", as it was before.
- **Not told:** a turn that was over before the hub looked, unless the hub had it in its marks already. The hub looks at the first write of a turn, and then at most every 0.5 s.

### A turn of Antigravity that an error has ended

It is "Stopped" in the list, with its reason, spoken and sent to the phone as one of Claude is. Nothing has to be connected for it.

- **Where it stands:** in `conversations/<id>.db`. The first field of the last row of `executor_metadata` is the reason for which the turn ended: 1 by an error, 2 by the user, 4 by itself, and others. The CLI writes it 0.1 to 0.5 s before its list says "idle" (1.6.7), so one look is enough. Seen live on 2027-01-02: ended by itself, by Esc, and with the network cut off, where it gave up after 135 s and nine tries.
- **A message of an error is no end.** With the network away the CLI tries up to nine times and writes such a message (`step_type` 17) for each, while the turn goes on. Only the reason counts.
- **Why:** the number that the service has answered with, in that last message: 429 is a limit, 401 a sign-in, 402 billing, anything else an error without a reason. The words of the message are never looked at. It is a message of Protocol Buffers without a description (`WireFields`); what is no such message has no number.
- **When it is read:** once, when a turn that was seen to work or wait is over, and again only while the file is locked. Two rows by their key, opened and closed like the list. In another format, or without the file, the turn is "Done", as it was before.
- **Not told:** a turn that ended before the hub looked, unless the hub had it in its marks already; one that the user has broken off.
- **Why not its `Stop` hook,** which gives a `terminationReason` too: it would need a line in the user's settings, and the agent would wait for it.

## Answering Codex

Built. Codex runs the hub's hook (`PermissionRequest`) as Claude does, by a plugin of its own that calls `notch-hook` with `--agent codex`. `HookRequests` takes in the requests of all agents that have the hook; what is particular to one is its `HookDialect`: `ClaudeDialect`, `CodexDialect`.

Tried on 2026-12-28 with Codex 0.180.0 in a folder of its own, with a small program in place of the model:

| What | What Codex does |
| --- | --- |
| The hook is running | Its own question does **not** stand yet. It shows "Asking in the notch" |
| The hook says allow | The command runs, once. The next one is asked about again |
| It says deny | "Blocked by hook", with our words, and the turn goes on |
| It says nothing, something broken, or is too slow | Codex's own question, as without the hub |
| The user presses Esc | The hook is killed, and the card goes |
| `codex exec` | The hook is asked too; without an answer Codex refuses by itself |

- **No card where Codex reviews the request itself** ("Approve for me" in its `/permissions`; `approvals_reviewer = "auto_review"`). Codex runs the hook before its reviewer, and a card would only hold that up for 20 s, or answer in its place. So the hook is let go of at once, without a word, and the session is not "Waiting". This never allows or denies anything.
  - **How it is known** (`TurnReviewer`): the hook is not told, but the record of the session, whose path the hook brings, has a line `turn_context` for each turn with the reviewer in it. Only when the last such line is of the turn that asks and says exactly `auto_review` is nobody asked. With any doubt there is a card: no such line, one of another turn or that cannot be read, another word, or more than 16 MB since. What is chosen in `/permissions` while a turn runs holds from the next turn on, for Codex and here.
  - **What it costs:** 2.4 ms for each request, 9 ms where 16 MB are looked through.
  - **A tool of an MCP server** has its card as before: an app may have a reviewer of its own, of which that line says nothing.
  - **On a server** the hook looks by the same rule, from helper 8 on ([remote-sessions.md](remote-sessions.md#the-sessions-of-codex)). With an earlier one there is a card as before.
  - **Tried** on 2027-01-02 with Codex 0.180.0, the real hook and a stand-in model: Codex asked its reviewer at once, and with the user as the reviewer the card came and "Allow" ran the command. Not tried: the default with OpenAI's own models, where Codex reviews by itself unless it is told otherwise.
  - Where a rule of an organization wants a person all the same, Codex asks in its own window, and the hub does not tell of it. Read in its source, not tried.
- **The card stands 20 s**, not 60: until it is gone the terminal says nothing. So does a card that can only be answered in Codex. "Leave to Codex" ends it at once. Should the hub hang, Codex goes on after 30 s.
- **Only what Codex tells in full can be answered.** A command can be asked for with more rights, such as the network or a folder to write to. Codex's own question names them; the hook is **not** told. Only `sandbox_permissions: require_escalated`, outside the sandbox altogether, is told. So a command without that is a notice: "Codex does not tell Notch Hub all that this would allow". So is every tool that is not a command, a change to files (`apply_patch`) or a tool of an MCP server.
- **The folder** is the one the command runs in, also when that is not the session's. A shell that the model asks for is not told, by Codex's own question neither; one at a made-up path was not used.
- **Used for real on 2026-12-28** with Codex 0.180 and its own model: the card of `echo` outside the sandbox came, and "Allow" ran it. "Deny" was tried only with the small program. A question that the model asks in the conversation is no request for a permission, and does not come to the notch.
- **"Waiting" in the list** (`CodexAsks`, `CodexLook`; tried on 2027-01-01 with Codex 0.180.0, the real hook and a stand-in model). The hook tells when a session asks. Nothing tells when it is answered in the terminal, but what follows can be seen:

  | After | What is seen | How soon |
  | --- | --- | --- |
  | Yes to a command | A child of the Codex that holds the session, leading a process group of its own. Codex starts each command so, also within its service (`codex app-server`); what it starts for itself, such as `git`, stays in its own group. The hub's own hook leads a group as well and is left out by its name | 0.25 s |
  | Yes to a change of files, or to a short command | The result in the session file (`…_output`) | at the write |
  | No, or Esc | The result, or the end of the turn (`turn_aborted`) | at the write |

  The hub hears of the child from the system (`NOTE_FORK`), only while somebody waits, and looks 0.2 s later, also where it was about to look anyway; no timer runs else. Seen once it holds, since a command may be over before its result is written. Where it is in doubt the session says "Working", as before, and never "Waiting" for nothing:
  - A tool of an MCP server, and a question about the network alone (`network-access …` in its description, by Codex's own text; not tried), may go on for minutes after a yes without a sign. They are marked only while the hook is there, which is as long as Codex itself stands still for the hub: up to 20 s, and not at all for what is a notice only.
  - When two commands of one session run side by side, the result of the other ends the waiting early. So does the start of another command in the same service, or of a hook of somebody else's: Codex starts those in the same way.
  - After the hub has been started anew, what was asked before is not known. Nor is it once the clock of this Mac was set back to before the question: every sign would look older than that.
  - 64 sessions are kept for each computer, so a server with many does not push out those of this Mac, and only where the id is one of letters, digits, `_` and `-`, 100 at most: Codex has UUIDs.
  - A turn that is over within half a second of the answer goes from "Waiting" to idle without "Done", as one of Claude does: whoever has just answered is there.
  - On a server the same rules count from helper 7 on, seen up to 2 s later: [remote-sessions.md](remote-sessions.md#the-messages). From an earlier one it is known only while the hook is there.

Not tried: the desktop app and the editors, a request of a subagent, a question about the network alone (it would be a notice).

## Antigravity

**Not answered.** Its only gate, `PreToolUse`, runs before every tool call and cannot tell whether a prompt would follow, so answering there would mean a card for each step. It also fails open: a hook that crashes or times out lets the call go on to the normal checks. Its hooks are never used to approve (`auto_approve`) until it has an event for requests. Read in its documentation on 2026-12-27 and 2027-01-02.

Sources: [Codex hooks](https://developers.openai.com/codex/hooks), [Antigravity hooks](https://antigravity.google/docs/hooks).

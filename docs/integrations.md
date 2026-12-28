# Built-in integrations

Status: built for Claude. Codex and Antigravity are design.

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

Finding an app never turns on answering. The hook is installed only when the user says so, for each config folder.

## Contract

```swift
// Core: what a source may say
enum SourceReport: Sendable { case nothing, sessions([Session]), failing(FailureReason, showing: [Session]) }
enum FailureReason: Sendable { case noAccess, unreadable }
```

`SessionSource` yields reports in place of bare lists. `failing` carries what could be read all the same: with one profile closed, the others stay in the list. A session is known by its source and its own id together (`SessionID`).

## Tests

No integrations at all; Claude absent, then installed, then removed while the hub runs; a new profile; an unreadable folder; one failing beside one working; a removal with a request open; an app that keeps crashing does not raise the load.

## Codex and Antigravity: what they allow

Read in their documentation on 2026-12-27, for Codex 0.180.0 and Antigravity CLI 1.6.4. Nothing was run yet.

| | Claude | Codex | Antigravity |
| --- | --- | --- | --- |
| Live sessions | Session files | Hooks: `SessionStart`, `UserPromptSubmit`, `Stop`, `Interrupt`, `SessionEnd` | Hooks: `SessionStart`, `PreInvocation`, `Stop` |
| "Waiting for you" | Session files | `PermissionRequest` | No event for it |
| Answering | `PermissionRequest`, beside the dialog | `PermissionRequest`, the same answer format | No event for a request |
| While the hook waits | The dialog is usable | By the wording of the docs the dialog comes only **after** the hook. To test | - |
| Turning on | By the user, for each profile | By the user, who also has to trust the hook in Codex | By the user |

**Codex** can be integrated as deeply as Claude. If the test shows that its dialog waits for the hook, the card gets a short time (about 15 s) and then hands over to Codex, or Codex gets notices only.

**Antigravity** gets sessions, without answering. Its only gate, `PreToolUse`, runs before every tool call and cannot tell whether a prompt would follow, so answering there would mean a card for each step. It also fails open: a hook that crashes or times out lets the call go on to the normal checks. Its hooks are never used to approve (`auto_approve`) until it has an event for requests.

A hook reports only what happens after it is turned on: sessions already open appear at their next event.

Sources: [Codex hooks](https://developers.openai.com/codex/hooks), [Antigravity hooks](https://antigravity.google/docs/hooks).

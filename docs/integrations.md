# Built-in integrations

Status: design. Version 1 builds it for Claude.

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
| The app is there but cannot be read | That it is failing, and why | One quiet line in the open list, never in the closed notch |

Absent is normal, failing is not. An empty list must never stand for "could not read".

## Behaviour

1. **The app appears:** the integration begins to report. No restart.
2. **It disappears:** what it showed goes at once, and open requests are released, so that the app's own dialog decides.
3. **It fails:** the integration tries again when something changes (a file, a launch of the app), with a growing pause. No timer runs while nothing changes.
4. **Its format changes:** all entries unreadable while its processes run means failing; some of them means the rest are shown.

For Claude: a watch on the home folder itself, not on what is inside it, notices `~/.claude` and new `~/.claude-<profile>` folders. The hook works the other way round and already keeps the promise: with the hub closed, removed or frozen it prints nothing, and Claude asks as usual.

Finding an app never turns on answering. The hook is installed only when the user says so, for each config folder.

## Contract

```swift
// Core: what a source may say
enum SourceReport: Sendable { case nothing, sessions([Session]), failing(FailureReason) }
```

`SessionSource` yields reports in place of bare lists. A session is known by its source and its own id together.

## Tests

No integrations at all; Claude absent, then installed, then removed while the hub runs; a new profile; an unreadable folder; one failing beside one working; a removal with a request open; an app that keeps crashing does not raise the load.

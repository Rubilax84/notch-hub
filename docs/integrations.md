# Integrations: apps that may or may not be there

Status: design, not built. Version 1 builds it for Claude only; the next app proves the border.

## The rule

**No app is required.** Notch Hub starts, works and looks right with none of them installed. An app may appear, disappear, break or be updated while the hub runs; nobody restarts anything, and one broken integration never touches another.

## States

| State | Meaning | In the notch | In settings |
| --- | --- | --- | --- |
| `absent` | Not on this Mac | Nothing, no error | "Not found" |
| `off` | The user turned it off | Nothing | "Off" |
| `idle` | Installed, nothing is running | Nothing | "Connected" |
| `active` | Has something to show | Its sessions or requests | "Connected" |
| `failing(reason)` | It is there, but cannot be read: no access, an unknown format, no answer | One quiet line in the open list, never in the closed notch | The reason and what to do |

Absent is normal, failing is not. An empty list must never stand for "could not read".

## Contracts

```swift
// Core
struct IntegrationID: Hashable, Sendable { let rawValue: String }

enum Presence: Equatable, Sendable { case absent, present, failing(FailureReason) }

/// Is the app here? Knows nothing of what the app offers.
protocol PresenceDetector: Sendable { func changes() -> AsyncStream<Presence> }

/// What an app offers. A port it does not have is nil, not an empty implementation.
struct Integration: Sendable {
  let id: IntegrationID
  let name: String
  let presence: any PresenceDetector
  let sessions: (any SessionSource)?
  let requests: (any RequestSource)?
}

/// Starts and stops the sources as apps come and go, and joins what they say.
actor IntegrationHub {
  init(_ integrations: [Integration])
  func snapshots() -> AsyncStream<HubSnapshot>   // sessions and the state of each integration
  func setEnabled(_ enabled: Bool, for id: IntegrationID)
}
```

`App` holds the only list of integrations. The hub and the screens never name an app. A session is known by its integration and its own id together, so two apps cannot collide.

## Life of an integration

1. **Appears:** its sources start. No restart of the hub.
2. **Disappears:** its sources stop and its sessions go at once: old data is not shown as live. Its open requests are released, so the app's own dialog decides.
3. **Fails:** the others go on. It is tried again when something changes (a file, a launch of the app, the list being opened), with a growing pause between tries. No timer runs while nothing changes.
4. **Changes its format:** entries that cannot be read are counted. All of them unreadable while its processes run means `failing(unknownFormat)`; some of them means the rest are shown.

## How presence is noticed, without polling

| What | Signal |
| --- | --- |
| A config folder (`~/.claude`, `~/.claude-<profile>`) | A watch on the home folder itself, not on what is inside it |
| A Mac app | Launch and quit notices of the system; a lookup by bundle id when the list is opened |
| A command line tool | A check of its known paths when the list is opened |
| A web service | Its own answer, only while the integration is on |

## The other direction

An app must also work without Notch Hub. The Claude hook already does: with the hub closed, removed or frozen it prints nothing, and Claude asks as usual. Every later integration has to keep that promise.

## SOLID

- **S** Detecting, reading and joining are separate: a new install path, a new format and a new joining rule change different types.
- **O** A new app is one new value in the list in `App`.
- **L** Every detector and source passes the same contract tests: absent at the start, appears, disappears, fails, comes back.
- **I** An app with sessions but no requests implements no request port.
- **D** The hub sees ports only.

## Performance and security

- An absent app costs one watch or nothing. A failing one costs nothing until something changes.
- An integration reads only what its adapter names, and is told nothing about the others.
- Finding an app never turns on answering: the hook is installed only when the user says so, for each config folder.

## Tests

No integrations at all; Claude absent, then installed, then removed while running; a new profile; an unreadable folder; one failing beside one working; the same session id in two apps; turning off with a request open; an app that keeps crashing does not raise the load.

## Left out on purpose

Plugins loaded at run time, a marketplace, foreign code inside the hub. An app the hub does not know sends its data instead: [external-data.md](external-data.md).

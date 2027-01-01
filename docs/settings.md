# Settings

## What it does

"Settings…" in the menu of the hub ("…" or a right click) opens an ordinary macOS settings window. Opening the app again, from Finder or Spotlight, shows it as well: on a Mac with neither a notch nor a capsule on the screen there is no other way in. So does opening a second copy, as from the disk image while the one in Applications runs: it has macOS open the first once more, and quits. At the very first start it opens by itself, once: without a notch nothing else would be seen of the hub. Whoever comes from an earlier version is not at a first start (`FirstStart`: nothing was ever chosen, and the folder that each version makes is not there). While it is in front the hub has a menu bar with Command-comma, Command-W and Command-Q.

| Tab | What is in it |
| --- | --- |
| General | Where the hub is, in one line: on the notch, or without one at the top of the display, by what is chosen for the capsule and the displays there are now; [Open at Login](open-at-login.md); on displays without a notch the capsule is there while something goes on, only when the user is needed, always, or never; whether the hub lights up when something happens, and whether it [glows while the Mac works hard](mac-load.md); [updates](updates.md), in the app that others get; the version; Quit |
| Plugins | Every module of the hub with a switch. One that is off does not run at all: it reads nothing, asks nobody and draws nothing. One that is on and lacks something says so under its name: "Needs gh or glab, signed in." for Code, "envai is not on this Mac." |
| Sessions | [Which agents bring their requests](connect.md), or why there is none to connect; answer requests from the notch, or leave them to Claude; how Claude goes on [after a plan](questions.md) that was approved from the notch, asked each time at first; show idle sessions, in which nothing happens now (else the hub only says how many there are, and its page has them); show background sessions, which a program has started for itself; one line more where macOS does not let the hub [choose tabs in a terminal](open-session.md) |
| Servers | [Other computers](remote-sessions.md) with Claude Code or Codex: add, how it stands with each, a switch, remove. Not there in an app that was built without the helpers |
| Programs | [Other programs and scripts](clients.md) that have asked to show something, each with a switch |
| Voice | Whether the hub [says aloud](voice.md) what happens, with the download it needs; how it stands now, in a line; an example; which kinds of things it speaks of, and whether with names; removing it from this Mac. Not there in an app that was built without the voice |
| Notifications | Whether the hub [writes to the user in Telegram](phone.md) while they are away: connecting a chat by a link or a QR code, to whom it is connected, a test, when it writes, whether with names of projects, disconnecting. Not there in an app that was built without the address of the relay |

Everything is on at first, but for the voice, for notifications and for idle and background sessions. A session that has finished a turn stays in the list until its result is put away. A request, and a session that waits for the user, are shown whatever is chosen for the capsule and for background sessions, but for "Never": then displays without a notch show nothing at all, and with no notch among them (the lid is closed) agents ask in their own windows.

## How it is built

- `SettingsWindow` shows the panes it is given (`SettingsPane`: title, symbol, content) and does not know what is set there. `App` composes the panes. Another tab is one more pane in `Wiring.swift`.
- `Preferences` keeps what was chosen in `UserDefaults`. A missing or broken value is the usual one. The choice of [Keep Mac Awake](keep-awake.md), which stands on the page of Mac, is kept here too. Of plugins it keeps those that are off, so a new one is on. The switches of the voice are in a part of its own, `VoiceChoices`: of its topics it keeps only those that were ever switched. Those of notifications are in `PhoneChoices`; with which chat the hub is connected is in a file of its own and never here. Of servers it keeps the name, whether it is on, and whether something of ours may be on it.
- `Plugins` makes a module when it is on and drops it when it is off; `ModuleHub.set` takes the new list, leaves the others undisturbed and starts a new module of the same id only after the old one has let go.
- **No request may hang unseen.** "Answer Requests from the Notch" and the switch of Sessions shut the gate of [architecture.md](architecture.md), Security, before anything leaves the screen.
- Sessions are left out of the list only where it is drawn: the broker and the cards know them all.
- Closing the window tells its panes nothing, for they are kept. What is to end then is told by `onClose`, as a link to a chat that nobody has taken yet.
- One window is made at the first opening and kept: it stays where the user put it. It is as tall as its pane; more than five servers are scrolled.
- "Settings…" closes the hub before it runs, or the window would stand behind it. "Show Closed Items" leaves it open: what comes back is seen there. A request stays open: it has to be dealt with.
- **The keyboard goes back.** When the window closes, AppKit would hand the keyboard to the next window of the app, which is the surface around the notch, and a key could press a button there. So the app hides for a moment, which gives the keyboard back to the app that had it. It does so only while it is active itself. The surfaces cannot hide.

## Performance and security

Nothing is made before the first opening, and nothing runs while the window is closed. While a chat is being connected the relay is asked every 3 s, until the tab or the window is left. The window grants nothing by itself. Adding a server puts something on it, after a sheet has said what.

## Known gaps

- An answer that is being sent while Sessions is switched off gets no "check in Claude" line if it fails.
- There is no choice of Claude's config folders: a folder left out could still send requests, and the limits read the same ones.
- Where the keyboard goes when the window closes while a request stands is seen by a person only: neither Return nor Space may press "Allow".

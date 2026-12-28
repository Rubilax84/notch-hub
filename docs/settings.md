# Settings

## What it does

"Settings…" in the menu of the hub ("…" or a right click) opens an ordinary macOS settings window. Opening the app again, from Finder or Spotlight, shows it as well: on a Mac with neither a notch nor a capsule on the screen there is no other way in. While it is in front the hub has a menu bar with Command-comma, Command-W and Command-Q.

| Tab | What is in it |
| --- | --- |
| General | [Open at Login](open-at-login.md), the version, Quit |

## How it is built

- `SettingsWindow` shows the panes it is given (`SettingsPane`: title, symbol, content) and does not know what is set there. `App` composes the panes. Another tab is one more pane in `AppDelegate`.
- One window is made at the first opening and kept: it stays where the user put it. It is as tall as its pane.
- A command of the menu closes the hub before it runs, or the window would stand behind it. A request stays open: it has to be dealt with.
- **The keyboard goes back.** When the window closes, AppKit would hand the keyboard to the next window of the app, which is the surface around the notch, and a key could press a button there. So the app hides for a moment, which gives the keyboard back to the app that had it. It does so only while it is active itself. The surfaces cannot hide.

## Performance and security

Nothing is made before the first opening, and nothing runs while the window is closed. The window grants nothing by itself.

## Known gaps

- Where the keyboard goes when the window closes while a request stands is seen by a person only: neither Return nor Space may press "Allow".

# Open at login

## What it does

The menu of the hub ("…" or a right click) has the switch "Open at Login". It is off until the user turns it on. With it on, macOS opens the hub at each login, and lists it in System Settings, General, Login Items & Extensions, where it can be switched off as well.

If macOS does not do as asked, the switch shows what is true and System Settings opens at that list. This happens above all when the user has switched the hub off there: an app cannot undo that by itself.

## How it is built

- `MenuSwitch` in `NotchShell` is something with a title that is on or off. The shell shows the switches it is given and does not know what they do. Another one for the whole app is one more class and one more item in `AppDelegate`.
- `OpenAtLogin` in `App` is the switch; `LoginItem` is what it needs of macOS; `MacLoginItem` is the only place that names `SMAppService`.
- The hub keeps no copy of the answer on disk. macOS is asked when the pointer comes to the closed hub and when it opens (about 1.3 ms, 6 ms the first time, on the Mac of 2026-12-28), never by a timer and not at the start.
- After each change the state is read again. It decides, not the error: macOS also reports an error when nothing had to be done, and may accept a call and still wait for the user's consent.

## Security

- Only the hub itself is registered, by the user's click, for this user alone. No helper, no administrator rights, no file written by the hub.
- macOS opens the app that lies at the registered place. Whoever can replace it there already has the rights of the user.

## Known gaps

- The app lies in `dist`, which each build makes anew. The switch was turned on by a person on 2026-12-28, macOS confirmed it, and it stayed on over a new build of the same code. A real login and a build of other code are not yet seen: look at the switch after a build. If the folder is moved or deleted, nothing opens at login.
- The tests use a stand-in for macOS and register nothing. That "…" shows the same menu as a right click is seen by eye only.

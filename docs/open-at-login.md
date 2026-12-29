# Open at login

## What it does

The settings have the switch "Open at Login", in the tab General. It is off until the user turns it on. With it on, macOS opens the hub at each login, and lists it in System Settings, General, Login Items & Extensions, where it can be switched off as well.

If macOS does not do as asked, the switch shows what is true and System Settings opens at that list. This happens above all when the user has switched the hub off there: an app cannot undo that by itself.

Where the app does not stay, on the disk image or run by macOS from a made-up place since it was not moved out of the downloads, the switch cannot be turned on and says "Move Notch Hub to Applications first." Turning it off always works.

## How it is built

- `OpenAtLogin` in `App` is the switch; `LoginItem` is what it needs of macOS; `MacLoginItem` is the only place that names `SMAppService`.
- Whether the app stays is asked of `Shelf`, as for [connecting agents](connect.md).
- The hub keeps no copy of the answer on disk. macOS is asked when the settings are opened and each time the user turns to their window (about 1.3 ms, 6 ms the first time, on the Mac of 2026-12-28), never by a timer and not at the start.
- After each change the state is read again. It decides, not the error: macOS also reports an error when nothing had to be done, and may accept a call and still wait for the user's consent.

## Security

- Only the hub itself is registered, by the user's click, for this user alone. No helper, no administrator rights, no file written by the hub.
- macOS opens the app that lies at the registered place. Whoever can replace it there already has the rights of the user.

## Known gaps

- The app lies in `dist`, which each build makes anew. The switch was turned on by a person on 2026-12-28, macOS confirmed it, and it stayed on over a new build of the same code. A real login and a build of other code are not yet seen: look at the switch after a build. If the folder is moved or deleted, nothing opens at login.
- The tests use a stand-in for macOS and register nothing.

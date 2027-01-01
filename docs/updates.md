# Updates

## What it does

The app that others get looks once a day for a new version of itself. Right after its start, or when the Mac was left alone for a while, a window may ask at once; it says in English what is new. At any other time the hub names the version in a line, "Version … is ready", and the closed notch shows an arrow until the hub was open. "Look" brings the window up. Nothing is loaded or installed before a yes; then the app is replaced and started again.

The settings, under General, have a switch for the daily look and "Check Now". Turned off, it also takes the line out of the hub; the settings go on telling of a version that waits. The menu bar, seen while the settings are open, has "Check for Updates…".

A build made with `build-app.sh` for one's own Mac has none of this: it knows no place for updates.

Versions lie at `notch.layerflow3d.com`. How one is given out: [release.md](release.md). The first was 0.2.0, on 2026-12-28.

## How it is built

- [Sparkle](https://sparkle-project.org) 2.11.2 does the work. `SparkleUpdates` is the only place that knows it.
- `UpdateFeature` has the port `Updater`, the store and the line in the hub. `App` makes both only where Info.plist names a place and a key.
- **One app holds everything.** To give away, the plugins and the helper for envai lie inside of the app (`Shelf`), so an update brings all of it. Beside a build for one's own Mac they lie in `dist`: without a certificate the helpers name the very app they belong to, and it could not hold them.
- **The helpers know the app by its certificate**, so they trust the next version as well. The plugins keep their version while the hook stays the same. When it changes, Claude reads the new one in place; Codex has a copy, so "Update Codex Connection" is offered again, and Codex asks anew whether to trust it.
- **Agents are not connected from a place that goes away:** a disk image, or the made-up place macOS runs an app from that was not moved out of the downloads.

## Performance and security

- One request a day for a list of about 1 KB, and one of about 21 MB for a version the user agreed to.
- An update is believed for its signature alone. The list and the image both need the one of our key; whoever holds the place can keep an update back, not put in one of their own. An older or equal version is never offered.
- The place learns the version of the app and of Sparkle and, as with any request, the address on the network. No languages, nothing of the Mac.
- Signed with a certificate of our own instead of a team of Apple's, the app needs the entitlement `disable-library-validation` to load Sparkle. A library of somebody else could then be loaded, but only by whoever can already change the app on the disk. The build for one's own Mac with an Apple certificate goes without. The other entitlement, to ask for control of a terminal, both have: [open-session.md](open-session.md).
- The helpers of Sparkle have no team of Apple's either, so while one runs as root any program on the Mac may speak to it. It runs so only where the user cannot change the app themselves and an administrator lets the update in. Up to Sparkle 2.11.1 that gave such a program root (GHSA-x8vx-9cjg-vr2f); from 2.11.2 on the helper is told by whoever starts it which app it replaces. The app still has to lie in a folder that only administrators can change, as Applications is.
- Not notarized: macOS stops the app once, until it is let through under "Privacy & Security".

## Tests

`swift test --filter 'UpdateFeatureTests|SparkleUpdatesTests|ShelfTests'`. What is installed and what is refused is tried on a built app by `scripts/check-update.py`: one update that must be installed, eight that must not (the same version, an older one, a spoiled image, another key, a changed or unsigned list, a missing image or list).

## Known gaps

- Whoever has the first installer, `notchHubSetup_0.1.0.pkg`, installs the next version by hand and deletes the folder "Notch Hub" in Applications.

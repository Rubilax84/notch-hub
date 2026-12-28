# Giving out a new version

1. Raise the number in `VERSION`.
2. Write what is new for the people who use the app in `docs/news/<version>.md`: in English only, a line or two, each beginning with `- `. Anything else is refused.
3. Commit, then `scripts/release.sh --rehearse`. It runs all tests, builds and signs the app, makes the disk image `notchHubMac_<version>.dmg`, tries updates with it on this Mac, and signs the list of versions. The files are in `.build/release-files`.

**The last step is missing:** nothing puts the files where people get them, because that place is not chosen yet.

There is no way back to an older version: an app never installs one. A bad version is mended by a newer one.

## What the Mac needs, once

- **The certificate** of the app: `scripts/signing.sh make`. It lies in a keychain of its own, `notch-hub-signing`, whose password is in the login keychain. It names nobody.
- **The key for updates**: `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account notch-hub`. It lies in the login keychain. Its public half and the address of the list go into `scripts/updates.conf`.

Neither belongs in the repository or in a chat. Without both nobody can update the apps that are already given out, so a copy belongs in a safe place outside of this Mac.

A rehearsal needs neither: `NOTCHHUB_KEYCHAIN` and `NOTCHHUB_KEYCHAIN_PASSWORD` name a certificate for the occasion, `NOTCHHUB_KEY_FILE` and `NOTCHHUB_KEY` a key, `NOTCHHUB_FEED` a list.

## The icon

`assets/NotchHub.icon` opens in Icon Composer, which comes with Xcode. The build makes every size and style of it.

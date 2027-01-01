# Giving out a new version

1. Raise the number in `VERSION`.
2. Write what is new for the people who use the app in `docs/news/<version>.md`: in English only, a line or two, each beginning with `- `. Anything else is refused.
3. Once, and again after a change of the model: `kokoro-v1.0-half.onnx` lies at the address `voice` in `scripts/updates.conf`, 163,500,798 bytes, SHA-256 `70857d9646498bd2886f6cd055bf08c3be001ce8b2af59f073f77b6692f2a34c` (`ModelFile.kokoro`; [voice.md](voice.md#the-model) says how it is made). Without it the voice of the app cannot be turned on. `release.sh` asks for it there as the app does, and goes no further when it is not the one: its size each time, and every byte of it where the last version had another model (`scripts/voice_on_site.py`).
4. Only if `phone` in `scripts/updates.conf` is not empty: the relay for notifications answers at that address ([phone.md](phone.md#by-the-owners-hand) says how it gets there). Without it nobody could turn notifications on. `release.sh` asks it for the state of a link that nobody has, which looks into its database and changes nothing, and goes no further unless the answer is the relay's own (`scripts/phone_on_site.py`). While it is empty, the app has no such tab and nothing is asked.
5. Commit. `scripts/release.sh --rehearse` does everything but the site and leaves the files in `.build/release-files`.
6. `scripts/release.sh`
7. In `site/index.html` put the new version, its size and its link, then `python3 -B scripts/publish_site.py` ([site.md](site.md)).
8. `git tag -a v<version> -m "Notch Hub <version>" && git push origin v<version>`

It runs all tests, builds and signs the app, makes the disk image `notchHubMac_<version>.dmg`, tries updates with it on this Mac, signs the image and the list of versions, and hands both to `scripts/publish.py`. That one uploads the image, fetches it from the site and compares it, and only then puts up the list the apps look at. In the end it deletes all but the newest three versions. When a step fails, the later ones do not happen, and people keep the version they have. A version that is on the site already is refused.

An app to give away is not built without `voice-parts`, the libraries and data of the voice ([voice.md](voice.md#in-the-app)). With them the image is about 21 MB.

The image is then at `https://notch.layerflow3d.com/mac/notchHubMac_<version>.dmg`.

The programs in it have no names of functions, which makes them half as large. A copy with the names stays in `.build/names/<version>` until `.build` is deleted: `atos -o <copy> -l <load address> <address>` reads a report of a crash with it.

There is no way back to an older version: an app never installs one. A bad version is mended by a newer one.

## What the Mac needs, once

- **The certificate** of the app: `scripts/signing.sh make`. It lies in a keychain of its own, `notch-hub-signing`, whose password is in the login keychain. It names nobody.
- **The key for updates**: `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account notch-hub`. It lies in the login keychain. Its public half and the address of the list go into `scripts/updates.conf`.

- **The storage** behind `notch.layerflow3d.com`: the bucket `notch-hub-updates` in Cloudflare R2, with this address as its custom domain. The key for it is a token with "Object Read & Write" for this bucket only, entered with `aws configure --profile notch-hub`. The region is `auto`, and `endpoint_url` of the profile is the address of the storage. A redirect rule of the domain, "Notch Hub: http to https", sends plain `http://` addresses to `https://`.

None of them belongs in the repository or in a chat. Without the first two nobody can update the apps that are already given out, so a copy of both belongs in a safe place outside of this Mac: `scripts/backup-keys.sh <folder>` makes an encrypted image of them, with a password you choose. The third can be made anew at any time.

A rehearsal can do without the first two: `NOTCHHUB_KEYCHAIN` and `NOTCHHUB_KEYCHAIN_PASSWORD` name a certificate for the occasion, `NOTCHHUB_KEY_FILE` and `NOTCHHUB_KEY` a key, `NOTCHHUB_FEED` a list, `NOTCHHUB_VOICE` the folder with the model of the voice, `NOTCHHUB_PHONE` the relay for notifications. With any of them set nothing is given out.

## The icon

`assets/NotchHub.icon` opens in Icon Composer, which comes with Xcode. The build makes every size and style of it.

It is Winslow Homer's Breezing Up (A Fair Wind), 1873–1876, in the public domain, from [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Winslow_Homer_-_Breezing_Up_(A_Fair_Wind)_-_Google_Art_Project.jpg), made lighter so that the boat still reads in the Dock. Four layers, from the front: `edge.svg`, a light edge along the shape macOS cuts (a continuous corner of 0.26 of the width; macOS's own edge is too faint on a painting); `notch.svg`; `glow.png`, a soft white light round the notch; `painting.jpg`. macOS adds the shadow.

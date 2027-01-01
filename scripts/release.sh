#!/bin/zsh
# Gives the version in VERSION to everybody who has the app: scripts/release.sh. With --rehearse it does all but the site.
# What it needs once, and how to write the news: docs/release.md. The files end up in .build/release-files.
set -euo pipefail
cd "${0:a:h}/.."
rehearses=${1:-}
[[ -z "$rehearses" || "$rehearses" == --rehearse ]] || { echo "release.sh [--rehearse]" >&2; exit 1; }
if [[ -z "$rehearses" ]]; then
  [[ -z $(git status --porcelain) ]] || { echo "commit first: a release is made of what is committed" >&2; exit 1; }
  # What a rehearsal may be given would make an app that nobody could update.
  [[ -z "${NOTCHHUB_KEYCHAIN:-}${NOTCHHUB_KEY_FILE:-}${NOTCHHUB_KEY:-}${NOTCHHUB_FEED:-}${NOTCHHUB_VOICE:-}${NOTCHHUB_PHONE:-}" ]] || { echo "keys or places of a rehearsal are set" >&2; exit 1; }
fi

tools=.build/artifacts/sparkle/Sparkle/bin
version=$(<VERSION)
news="docs/news/$version.md"
[[ -f "$news" ]] || { echo "no $news: write what is new first" >&2; exit 1; }
python3 scripts/news.py "$news"
. scripts/updates.conf
feed=${NOTCHHUB_FEED:-$feed}
# The key of a rehearsal is a file; the real one stays in the keychain, and macOS may ask to let these two tools use it.
signer=(--account notch-hub)
[[ -z "${NOTCHHUB_KEY_FILE:-}" ]] || signer=(--ed-key-file "$NOTCHHUB_KEY_FILE")

python3 scripts/test_publish.py
python3 scripts/test_voice_on_site.py
python3 scripts/voice_on_site.py "${NOTCHHUB_VOICE:-$voice}" # only read: without the model there nobody could turn the voice on
python3 scripts/test_phone_on_site.py
phone=${NOTCHHUB_PHONE:-$phone}
[[ -z "$phone" ]] || python3 scripts/phone_on_site.py "$phone" # only read: with an address that does not answer nobody could connect
(cd helper && cargo test --quiet --locked) # first: `swift test` tries the hub with the helper that this builds
swift test
place="$PWD/.build/release-files"
rm -rf "$place"; mkdir -p "$place"
image=$(scripts/dmg.sh "$place" | tail -1)
swift build --product UpdateProbe
volume=$(mktemp -d)
trap 'hdiutil detach -quiet "$volume" 2>/dev/null || true; rmdir "$volume"' EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$volume" "$image"
python3 scripts/check-update.py "$volume/Notch Hub.app"
hdiutil detach -quiet "$volume" # Sparkle opens the image itself, and cannot while it is open here

cp "$news" "$place/${image:t:r}.md"
"$tools/generate_appcast" $signer --embed-release-notes --maximum-deltas 0 --download-url-prefix "${feed:h}/" "$place"
"$tools/sign_update" $signer --verify "$place/appcast.xml"
rm "$place/${image:t:r}.md"
if [[ -n "$rehearses" ]]; then echo "Rehearsed, nothing is on the site: $place"; exit; fi
python3 scripts/publish.py "$image" "$place/appcast.xml"

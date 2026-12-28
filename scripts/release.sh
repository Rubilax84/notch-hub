#!/bin/zsh
# Makes the version in VERSION ready to be given to everybody who has the app: scripts/release.sh --rehearse
# What it needs once, and how to write the news: docs/release.md. The files end up in .build/release-files; nothing leaves this Mac.
set -euo pipefail
cd "${0:a:h}/.."
[[ "${1:-}" == --rehearse ]] || { echo "only --rehearse so far: where versions are given out is not decided, see docs/release.md" >&2; exit 1; }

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
echo "Rehearsed, nothing was given out: $place"

#!/bin/zsh
# Makes the disk image to give to others: scripts/dmg.sh <folder for the image>. The name tells the version: notchHubMac_0.2.0.dmg
set -euo pipefail
place=$(cd "$1" && pwd)
cd "${0:a:h}/.."
version=$(<VERSION)
out="$place/notchHubMac_$version.dmg"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A build apart, so that `dist` stays as it is.
TO_GIVE_AWAY=1 ./scripts/build-app.sh "$work/built" >&2
mkdir "$work/image"
mv "$work/built/NotchHub.app" "$work/image/Notch Hub.app"
ln -s /Applications "$work/image/Applications"
cp docs/how-to-open.txt "$work/image/How to open.txt"
# Whoever gets it learns nothing of who built it.
if LC_ALL=C grep -rqaiF "$(id -un)" "$work/image/Notch Hub.app" "$work/image/How to open.txt"; then echo "the app names the user of this Mac" >&2; exit 1; fi
hdiutil create -quiet -ov -volname "Notch Hub" -format ULFO -srcfolder "$work/image" "$out"
echo "$out"

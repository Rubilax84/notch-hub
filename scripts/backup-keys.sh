#!/bin/zsh
# Puts a copy of the certificate and of the key for updates into an encrypted disk image: scripts/backup-keys.sh <folder>
# Run it yourself, in a terminal: it asks for a new password for the image, which nobody but you is to know. Without these two nobody can
# update the apps that are already given out. How to put them back is written in the image.
set -euo pipefail
place=$(cd "${1:?which folder is the copy to lie in}" && pwd)
cd "${0:a:h}/.."
service=notch-hub-signing
out="$place/notchHubKeys.dmg"
[[ ! -e "$out" ]] || { echo "it is there already: $out" >&2; exit 1; }

umask 077
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
cp "$HOME/Library/Keychains/$service.keychain-db" "$folder/"
security find-generic-password -s "$service" -w > "$folder/password of the keychain.txt"
.build/artifacts/sparkle/Sparkle/bin/generate_keys --account notch-hub -x "$folder/key for updates" > /dev/null
cat > "$folder/How to put them back.txt" <<'T'
On the new Mac, in a terminal, from this folder:

cp notch-hub-signing.keychain-db ~/Library/Keychains/
security add-generic-password -a "$USER" -s notch-hub-signing -w "$(cat 'password of the keychain.txt')" -T /usr/bin/security

and from the folder of the project, after `swift build`:

.build/artifacts/sparkle/Sparkle/bin/generate_keys --account notch-hub -f "<this folder>/key for updates"
T
for left in 2 1 0; do
  if hdiutil create -quiet -encryption AES-256 -volname "Notch Hub keys" -format UDZO -srcfolder "$folder" "$out"; then
    echo "The copy is made: $out"
    exit
  fi
  echo "No copy was made. Most likely the two passwords were not the same." >&2
  (( left == 0 )) || echo "Once more:" >&2
done
exit 1

#!/bin/zsh
# The certificate of the app that others get, so that macOS and the hub's helpers take a new version for the same app.
#   scripts/signing.sh make     makes it, once; does nothing when it is there
#   scripts/signing.sh open     unlocks it and prints its SHA-1 and its keychain
# It is self-signed and names nobody. It lives in a keychain of its own; the password of that lies in the login keychain.
# For a rehearsal NOTCHHUB_KEYCHAIN and NOTCHHUB_KEYCHAIN_PASSWORD name another one, and the login keychain is left alone.
set -euo pipefail

title="Notch Hub"
service="notch-hub-signing"
keychain="${NOTCHHUB_KEYCHAIN:-$HOME/Library/Keychains/$service.keychain-db}"

make() {
  [[ ! -f "$keychain" ]] || { echo "It is there already: $keychain"; return; }
  local folder password
  folder=$(mktemp -d)
  trap "rm -rf '$folder'" EXIT
  password=${NOTCHHUB_KEYCHAIN_PASSWORD:-$(openssl rand -hex 24)}
  openssl req -x509 -newkey rsa:3072 -nodes -keyout "$folder/key" -out "$folder/certificate" -days 7300 -subj "/CN=$title" \
    -addext "basicConstraints=critical,CA:false" -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null
  openssl pkcs12 -export -inkey "$folder/key" -in "$folder/certificate" -out "$folder/both" -passout "pass:$password" 2>/dev/null
  security create-keychain -p "$password" "$keychain"
  # Half a keychain would count as one that is there.
  trap "rm -rf '$folder'; security delete-keychain '$keychain' 2>/dev/null || true" EXIT
  security import "$folder/both" -k "$keychain" -f pkcs12 -P "$password" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
  [[ -n "${NOTCHHUB_KEYCHAIN_PASSWORD:-}" ]] || security add-generic-password -a "$USER" -s "$service" -l "Notch Hub signing keychain" -w "$password" -T /usr/bin/security
  trap "rm -rf '$folder'" EXIT
  echo "Made $keychain"
}

open() {
  [[ -f "$keychain" ]] || { echo "no certificate: run scripts/signing.sh make first" >&2; exit 1; }
  security unlock-keychain -p "${NOTCHHUB_KEYCHAIN_PASSWORD:-$(security find-generic-password -s "$service" -w)}" "$keychain"
  echo "$(security find-identity -p codesigning "$keychain" | awk '/"/ { print $2; exit }') $keychain"
}

case "${1:-}" in
  make) make ;;
  open) open ;;
  *) echo "signing.sh make | open" >&2; exit 1 ;;
esac

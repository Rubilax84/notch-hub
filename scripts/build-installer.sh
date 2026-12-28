#!/bin/bash
# Builds an installer to give away: dist-installer/notchHubSetup_<version>.pkg, for a Mac with Apple silicon.
# Nothing in it is signed with a certificate, which would show the name and the Apple ID of whoever built it. So macOS stops it at first, and
# it has to be let through once in System Settings. What the installer puts in place is not stopped again.
set -euo pipefail
cd "$(dirname "$0")/.."
out=dist-installer
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A build apart, so that `dist` stays as it is.
TO_GIVE_AWAY=1 ./scripts/build-app.sh "$work/root"
app=$work/root/NotchHub.app
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
signature=$(codesign --display --verbose=3 "$app" 2>&1)
grep -q '^Signature=adhoc' <<< "$signature" || { echo "the app is signed with a certificate" >&2; exit 1; }

# Else the installer would put the app wherever this Mac has another copy of it.
pkgbuild --quiet --analyze --root "$work/root" "$work/parts.plist"
plutil -replace 0.BundleIsRelocatable -bool false "$work/parts.plist"

mkdir "$work/scripts" "$work/pages"
cat > "$work/scripts/preinstall" <<'P'
#!/bin/sh
pkill -x NotchHub
exit 0
P
cat > "$work/scripts/postinstall" <<'P'
#!/bin/sh
# For the person at the screen, not for root, which the installer runs as.
user=$(stat -f %Su /dev/console)
[ "$user" = root ] || launchctl asuser "$(id -u "$user")" sudo -u "$user" open "/Applications/Notch Hub/NotchHub.app"
exit 0
P
chmod +x "$work/scripts/"*
cat > "$work/pages/conclusion.html" <<'P'
<html><head><meta charset="utf-8"><style>:root{color-scheme:light dark}body{font:13px -apple-system}code{font:12px Menlo}</style></head><body>
<h2>Notch Hub is running</h2>
<p>Rest the pointer on the notch to open it. On a display without a notch it shows up when something goes on. The settings are behind “…”.</p>
<p>To answer Claude Code’s requests from the notch, run this once in Terminal, then start Claude anew:</p>
<p><code>claude plugin marketplace add "/Applications/Notch Hub" &amp;&amp; claude plugin install notch-hub@notch-hub-local</code></p>
<p>To take it all out: <code>claude plugin uninstall notch-hub@notch-hub-local</code>, quit Notch Hub and delete the folder “Notch Hub” in Applications.</p>
</body></html>
P
pkgbuild --quiet --root "$work/root" --component-plist "$work/parts.plist" --scripts "$work/scripts" --ownership recommended \
  --identifier com.rubilax84.notchhub.installer --version "$version" --install-location "/Applications/Notch Hub" "$work/hub.pkg"
cat > "$work/distribution.xml" <<P
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>Notch Hub $version</title>
  <options customize="never" require-scripts="false" hostArchitectures="arm64"/>
  <domains enable_localSystem="true"/>
  <volume-check><allowed-os-versions><os-version min="26.0"/></allowed-os-versions></volume-check>
  <conclusion file="conclusion.html" mime-type="text/html"/>
  <choices-outline><line choice="hub"/></choices-outline>
  <choice id="hub" title="Notch Hub"><pkg-ref id="com.rubilax84.notchhub.installer"/></choice>
  <pkg-ref id="com.rubilax84.notchhub.installer" version="$version">hub.pkg</pkg-ref>
</installer-gui-script>
P
mkdir -p "$out"
productbuild --quiet --distribution "$work/distribution.xml" --package-path "$work" --resources "$work/pages" "$work/named.pkg"
# An archive names the owner of each file. This one is made again without.
mkdir "$work/open"
(cd "$work/open" && xar -xf "$work/named.pkg" && chmod -R u=rwX,go=rX .)
installer=$PWD/$out/notchHubSetup_$version.pkg
rm -f "$installer"
(cd "$work/open" && xar --distribution --compression none -cf "$installer" *)

# Whoever gets it learns nothing of who built it.
pkgutil --expand-full "$installer" "$work/check"
if grep -rqai "$(id -un)" "$work/check" || xar --dump-toc=- -f "$installer" | grep -qi "$(id -un)"; then
  rm "$installer"
  echo "the installer names the user of this Mac" >&2
  exit 1
fi
echo "$out/notchHubSetup_$version.pkg"

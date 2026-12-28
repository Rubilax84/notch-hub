#!/bin/bash
# Builds NotchHub.app and the plugins for Claude Code and Codex into dist, or into the folder given.
# Signed with the certificate named by `git config notchhub.identity` (its SHA-1), kept out of the repository. Without one the signature is
# ad hoc. Both are good for this Mac, not for giving away: TO_GIVE_AWAY=1, set by build-installer.sh, leaves out the certificate and all that
# names the folders of this Mac, and with them its user.
set -euo pipefail
cd "$(dirname "$0")/.."
dist=${1:-dist}
identity=$(git config --get notchhub.identity || echo -)
bare() { :; }
if [ -n "${TO_GIVE_AWAY:-}" ]; then
  identity=-
  bare() { strip -S "$1" 2> /dev/null; } # before it is signed
fi
swift build -c release --product NotchHub
swift build -c release --product notch-hook
products=$(swift build -c release --show-bin-path)

app=$dist/NotchHub.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$products/NotchHub" "$app/Contents/MacOS/"
bare "$app/Contents/MacOS/NotchHub"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.rubilax84.notchhub</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleName</key><string>Notch Hub</string>
<key>CFBundleExecutable</key><string>NotchHub</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
<key>LSMultipleInstancesProhibited</key><true/>
</dict></plist>
P
# The hardened runtime keeps foreign code out of the process, which the check of the signature would not notice.
codesign --force --options runtime --timestamp=none --sign "$identity" "$app"
fact() { codesign --display --verbose=3 "$app" 2>&1 | sed -n "s/^$1=//p"; }

# The helper sends requests only to the app this describes. With a certificate that is any build of the team, so the plugin stays as it is
# when only the app changes. Without one it is this very build.
if [ "$identity" = - ]; then
  requirement="cdhash H\"$(fact CDHash)\""
else
  team=$(fact TeamIdentifier)
  [[ $team =~ ^[A-Z0-9]{10}$ ]] || { echo "the certificate names no team: '$team'" >&2; exit 1; }
  requirement="identifier \"com.rubilax84.notchhub\" and anchor apple generic and certificate leaf[subject.OU] = \"$team\""
fi
codesign --verify -R="$requirement" "$app"

# What envai asks through. envai runs a copy of its own of it, so what the app has to be is written into the program, under its signature.
written=$(mktemp)
trap 'rm -f "$written"' EXIT
echo "$requirement" > "$written"
swift build -c release --product notch-envai -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __requirement -Xlinker "$written"
rm -rf "$dist/envai"
mkdir -p "$dist/envai"
cp "$products/notch-envai" "$dist/envai/"
bare "$dist/envai/notch-envai"
codesign --force --options runtime --sign - "$dist/envai/notch-envai"

plugin=$dist/plugin
rm -rf "$plugin"
mkdir -p "$plugin/.claude-plugin" "$plugin/hooks" "$plugin/helper"
cp "$products/notch-hook" "$plugin/helper/"
bare "$plugin/helper/notch-hook"
# Ad hoc in any case: a certificate would add the time, and make other bytes of the same helper each time.
codesign --force --options runtime --sign - "$plugin/helper/notch-hook"
echo "$requirement" > "$plugin/helper/requirement.txt"
# Seconds: longer than the helper waits (70), which waits longer than a card stands in the app (60).
cat > "$plugin/hooks/hooks.json" <<'P'
{
  "hooks": {
    "PermissionRequest": [
      {
        "hooks": [
          { "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/helper/notch-hook", "args": [], "timeout": 90 }
        ]
      }
    ]
  }
}
P
# Claude Code keeps its copy of a plugin until the version changes, so the version follows what is in it.
content=$(cat "$plugin/helper/notch-hook" "$plugin/helper/requirement.txt" "$plugin/hooks/hooks.json" | shasum -a 256)
cat > "$plugin/.claude-plugin/plugin.json" <<P
{
  "name": "notch-hub",
  "displayName": "Notch Hub",
  "version": "0.1.0+${content:0:12}",
  "description": "Shows permission requests in the MacBook notch, where they can be allowed or denied",
  "author": { "name": "Notch Hub" }
}
P
# A catalogue of this one plugin, so that Claude Code can install it from here: README.md.
mkdir -p "$dist/.claude-plugin"
cat > "$dist/.claude-plugin/marketplace.json" <<'P'
{
  "name": "notch-hub-local",
  "description": "The Notch Hub plugin built on this Mac",
  "owner": { "name": "Notch Hub" },
  "plugins": [
    {
      "name": "notch-hub",
      "source": "./plugin",
      "description": "Shows permission requests in the MacBook notch, where they can be allowed or denied"
    }
  ]
}
P

# The same helper for Codex, which has a catalogue and a manifest of its own.
codex=$dist/codex
rm -rf "$codex"
mkdir -p "$codex/.agents/plugins" "$codex/plugin/.codex-plugin" "$codex/plugin/hooks"
cp -R "$plugin/helper" "$codex/plugin/"
# Codex asks by itself only after the hook. The card stands 20 s; should the app hang, Codex goes on after 30.
cat > "$codex/plugin/hooks/hooks.json" <<'P'
{
  "hooks": {
    "PermissionRequest": [
      {
        "hooks": [
          { "type": "command", "command": "\"${PLUGIN_ROOT}/helper/notch-hook\" --agent codex", "timeout": 30, "statusMessage": "Asking in the notch" }
        ]
      }
    ]
  }
}
P
# Codex keeps its copy until the version changes, and asks the user to trust a new one.
content=$(cat "$codex/plugin/helper/notch-hook" "$codex/plugin/helper/requirement.txt" "$codex/plugin/hooks/hooks.json" | shasum -a 256)
cat > "$codex/plugin/.codex-plugin/plugin.json" <<P
{
  "name": "notch-hub",
  "version": "0.1.0+${content:0:12}",
  "description": "Shows permission requests in the MacBook notch, where they can be allowed or denied",
  "author": { "name": "Notch Hub" },
  "hooks": "./hooks/hooks.json"
}
P
cat > "$codex/.agents/plugins/marketplace.json" <<'P'
{
  "name": "notch-hub-local",
  "plugins": [
    {
      "name": "notch-hub",
      "source": { "source": "local", "path": "./plugin" },
      "policy": { "installation": "AVAILABLE", "authentication": "ON_INSTALL" },
      "category": "Productivity"
    }
  ]
}
P
echo "$app"
echo "$plugin"
echo "$codex"
echo "$dist/envai/notch-envai"

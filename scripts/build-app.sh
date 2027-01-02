#!/bin/bash
# Builds NotchHub.app and what it gives to other programs: the plugins for Claude Code and Codex, the helper for envai and those for servers.
# The last need Rust with four targets (README.md). Without it they are left out, and the app says nothing of servers.
# The voice needs what scripts/voice-parts.sh lays out. Without that it is left out too.
# Notifications need the address of the relay, from scripts/updates.conf or for a trial from NOTCHHUB_PHONE. Without one they are left out.
# For this Mac they lie beside the app, in dist or in the folder given. It is signed with the certificate named by
# `git config notchhub.identity` (its SHA-1), kept out of the repository; without one the signature is ad hoc.
# TO_GIVE_AWAY=1, set by dmg.sh, makes the app that others get: all of it inside, so that an update brings all of it; signed with the hub's own
# certificate (signing.sh), which names nobody; without the names of this Mac's folders; and with the place it gets its updates from.
set -euo pipefail
cd "$(dirname "$0")/.."
dist=${1:-dist}
version=$(cat VERSION)
bare() { :; }
. scripts/updates.conf
if [ -n "${TO_GIVE_AWAY:-}" ]; then
  feed=${NOTCHHUB_FEED:-$feed} key=${NOTCHHUB_KEY:-$key}
  [ -n "$feed" ] && [ -n "$key" ] || { echo "no place or no key for updates: scripts/updates.conf" >&2; exit 1; }
  own=($(scripts/signing.sh open)) # the certificate and its keychain
  signed_by=(--sign "${own[0]}" --keychain "${own[1]}")
  # Before it is signed. The names of functions are half of each program; a copy with them stays here, for whoever has to read a report of a crash.
  names=.build/names/$version
  mkdir -p "$names"
  bare() { cp "$1" "$names/" && strip -x "$1" 2> /dev/null; }
else
  identity=$(git config --get notchhub.identity || echo -)
  signed_by=(--sign "$identity")
fi
# Asked first: an app to give away is not built for nothing.
servers=({x86_64,aarch64}-{unknown-linux-musl,apple-darwin})
has_rust() {
  command -v cargo > /dev/null || return 1
  for machine in "${servers[@]}"; do [ -d "$(rustc --print target-libdir --target "$machine" 2> /dev/null)" ] || return 1; done
}
if ! has_rust; then
  echo "without the helpers for servers: Rust or its targets ${servers[*]} are not here" >&2
  [ -z "${TO_GIVE_AWAY:-}" ] || exit 1
  servers=()
fi
parts=voice-parts
if ! [ -d $parts/lib ] || ! [ -d $parts/data ] || ! [ -d $parts/licences ]; then
  echo "without the voice: its libraries are not here, see scripts/voice-parts.sh" >&2
  [ -z "${TO_GIVE_AWAY:-}" ] || exit 1
  parts=
fi
swift build -c release --product NotchHub
for hook in notch-hook notch-hook-claude; do swift build -c release --product $hook; done
[ -z "$parts" ] || swift build -c release --product notch-voice
products=$(swift build -c release --show-bin-path)

app=$dist/NotchHub.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp "$products/NotchHub" "$app/Contents/MacOS/"
bare "$app/Contents/MacOS/NotchHub"
# The app is not sandboxed and asks for nothing by XPC; the headers are for whoever builds.
cp -R "$products/Sparkle.framework" "$app/Contents/Frameworks/"
sparkle=$app/Contents/Frameworks/Sparkle.framework
rm -rf "$sparkle/"{,Versions/B/}{XPCServices,Headers,PrivateHeaders,Modules}
# Both licences ask to go along with every copy.
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$app/Contents/Resources/Sparkle LICENSE.txt"
# The helpers for servers have parts of Rust's own library and of musl in them.
[ ${#servers[@]} = 0 ] || cp "$(rustc --print sysroot)/share/doc/rust/COPYRIGHT-library.html" "$app/Contents/Resources/Rust LICENSES.html"
# A program of its own, so that its memory goes back and a crash in it is not one of the app. Its libraries and data: docs/voice.md.
voice_program=$app/Contents/Helpers/notch-voice
if [ -n "$parts" ]; then
  mkdir "$app/Contents/Helpers"
  cp "$products/notch-voice" "$voice_program"
  bare "$voice_program"
  cp $parts/lib/*.dylib "$app/Contents/Frameworks/"
  cp -R $parts/data "$app/Contents/Resources/voice"
  cp $parts/licences/*.txt "$app/Contents/Resources/"
fi
facts=$(mktemp -d)
trap 'rm -rf "$facts"' EXIT
xcrun actool assets/NotchHub.icon --compile "$app/Contents/Resources" --app-icon NotchHub --platform macosx --minimum-deployment-target 26.0 \
  --output-partial-info-plist "$facts/icon.plist" --errors --output-format human-readable-text > "$facts/icon.log" || { cat "$facts/icon.log" >&2; exit 1; }
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.rubilax84.notchhub</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleName</key><string>Notch Hub</string>
<key>CFBundleExecutable</key><string>NotchHub</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>CFBundleIconFile</key><string>NotchHub</string>
<key>CFBundleIconName</key><string>NotchHub</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Notch Hub reaches the servers you add in its settings. Without servers it does not use your local network.</string>
<key>NSAppleEventsUsageDescription</key><string>A click on a session brings up its tab in your terminal. Notch Hub asks only which tab that is. It never reads what is in a tab, and never types.</string>
<key>LSMultipleInstancesProhibited</key><true/>
</dict></plist>
P
phone=${NOTCHHUB_PHONE:-$phone}
[ -z "$phone" ] || plutil -insert NotchPhoneRelay -string "$phone" "$app/Contents/Info.plist"
[ -z "$parts" ] || plutil -insert NotchVoiceSource -string "${NOTCHHUB_VOICE:-$voice}" "$app/Contents/Info.plist"
fact() { codesign --display --verbose=3 "$app" 2>&1 | sed -n "s/^$1=//p"; }
# The hardened runtime keeps foreign code out of the process, which the check of the signature would not notice.
seal() {
  local how=(--force --options runtime --timestamp=none "${signed_by[@]}") may=hub
  codesign "${how[@]}" "$sparkle/Versions/B/Autoupdate"
  codesign "${how[@]}" "$sparkle/Versions/B/Updater.app"
  codesign "${how[@]}" "$sparkle"
  # Without a team of Apple's an app may load a framework of its own only with this entitlement, and so may the program that speaks.
  local loads=()
  if [ "$(codesign --display --verbose=3 "$sparkle" 2>&1 | sed -n 's/^TeamIdentifier=//p')" = "not set" ]; then
    may=hub-without-team
    echo '{"com.apple.security.cs.disable-library-validation":true}' | plutil -convert xml1 -o "$facts/loads.entitlements" -
    loads=(--entitlements "$facts/loads.entitlements")
  fi
  if [ -n "$parts" ]; then
    for library in $parts/lib/*.dylib; do codesign "${how[@]}" "$app/Contents/Frameworks/$(basename "$library")"; done
    codesign "${how[@]}" ${loads[@]+"${loads[@]}"} "$voice_program"
  fi
  codesign "${how[@]}" --entitlements "scripts/$may.entitlements" "$app"
}
# Whether macOS may ask the user to let this program control another app. Without that a click never reaches the tab, and nothing says why.
may_automate() { [[ $(codesign --display --entitlements - --xml "$1" 2> /dev/null) = *com.apple.security.automation.apple-events* ]]; }

# The helpers send requests only to the app this describes. With a certificate that is any build signed with it, so the plugins stay as they are
# when only the app changes. Without one it is this very build, so they cannot lie inside.
if [ -n "${TO_GIVE_AWAY:-}" ]; then
  requirement="identifier \"com.rubilax84.notchhub\" and certificate leaf = H\"${own[0]}\""
  shelf=$app/Contents/Resources # sealed at the end, with all that is in it
  plutil -insert SUFeedURL -string "$feed" "$app/Contents/Info.plist"
  plutil -insert SUPublicEDKey -string "$key" "$app/Contents/Info.plist"
  # One place, one key, everything there signed with it and checked before it is opened, nothing installed without a yes.
  for yes in SURequireSignedFeed SUVerifyUpdateBeforeExtraction SUEnableAutomaticChecks; do plutil -insert $yes -bool true "$app/Contents/Info.plist"; done
  for no in SUAllowsAutomaticUpdates SUAllowsPackageUpdates; do plutil -insert $no -bool false "$app/Contents/Info.plist"; done
else
  shelf=$dist
  seal
  if [ "$identity" = - ]; then
    requirement="cdhash H\"$(fact CDHash)\""
  else
    team=$(fact TeamIdentifier)
    [[ $team =~ ^[A-Z0-9]{10}$ ]] || { echo "the certificate names no team: '$team'" >&2; exit 1; }
    requirement="identifier \"com.rubilax84.notchhub\" and anchor apple generic and certificate leaf[subject.OU] = \"$team\""
  fi
fi

# What envai asks through. envai runs a copy of its own of it, so what the app has to be is written into the program, under its signature.
written=$facts/requirement
echo "$requirement" > "$written"
for asker in notch-envai notch-hub; do swift build -c release --product $asker -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __requirement -Xlinker "$written"; done
rm -rf "$shelf/envai"
mkdir -p "$shelf/envai"
cp "$products/notch-envai" "$shelf/envai/"
bare "$shelf/envai/notch-envai"
codesign --force --options runtime --sign - "$shelf/envai/notch-envai"

# What scripts show things with.
rm -rf "$shelf/bin"
mkdir -p "$shelf/bin"
cp "$products/notch-hub" "$shelf/bin/"
bare "$shelf/bin/notch-hub"
codesign --force --options runtime --sign - "$shelf/bin/notch-hub"

# What is put on a server when the user adds it. Its plugin is inside (helper/plugin). It names nobody and no app: it is reached over ssh alone.
rm -rf "$shelf/remote"
for machine in ${servers[@]+"${servers[@]}"}; do
  (cd helper && MACOSX_DEPLOYMENT_TARGET=13.0 cargo build --quiet --release --locked --target-dir target --target "$machine")
  [[ $machine = *-linux-* ]] || continue
  mkdir -p "$shelf/remote/${machine%%-*}"
  cp "helper/target/$machine/release/notch-remote" "$shelf/remote/${machine%%-*}/"
done
# One program for every Mac. Those with a processor of Apple's start nothing without a signature; it names nobody.
if [ ${#servers[@]} != 0 ]; then
  mkdir -p "$shelf/remote/mac"
  lipo -create helper/target/{x86_64,aarch64}-apple-darwin/release/notch-remote -output "$shelf/remote/mac/notch-remote"
  codesign --force --options runtime --sign - "$shelf/remote/mac/notch-remote"
fi

plugin=$shelf/plugin
rm -rf "$plugin"
mkdir -p "$plugin/.claude-plugin" "$plugin/hooks"
# lay_helper <program> <folder>: under one name in both plugins. A session that runs already starts it by that one.
lay_helper() {
  mkdir -p "$2"
  cp "$products/$1" "$2/"
  bare "$2/$1"
  [ "$1" = notch-hook ] || mv "$2/$1" "$2/notch-hook"
  # Ad hoc in any case: a certificate would add the time, and make other bytes of the same helper each time.
  codesign --force --options runtime --sign - "$2/notch-hook"
  echo "$requirement" > "$2/requirement.txt"
}
lay_helper notch-hook-claude "$plugin/helper"
# Seconds: Claude waits longer than the helper, and that longer than any card stands: the table in docs/questions.md.
cat > "$plugin/hooks/hooks.json" <<'P'
{
  "hooks": {
    "PermissionRequest": [
      {
        "hooks": [
          { "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/helper/notch-hook", "args": ["--patience", "670"], "timeout": 690 }
        ]
      }
    ],
    "StopFailure": [
      {
        "hooks": [
          { "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/helper/notch-hook", "args": ["--stopped"], "timeout": 10 }
        ]
      }
    ],
    "Interrupt": [
      {
        "hooks": [
          { "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/helper/notch-hook", "args": ["--interrupted"], "timeout": 10 }
        ]
      }
    ],
    "UserPromptSubmit": [
      {
        "hooks": [
          { "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/helper/notch-hook", "args": ["--mode"], "timeout": 10 }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          { "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/helper/notch-hook", "args": ["--mode"], "timeout": 10 }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "mcp__ccd_turn__wrap_up",
        "hooks": [
          { "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/helper/notch-hook", "args": ["--asked"], "timeout": 10 }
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
mkdir -p "$shelf/.claude-plugin"
cat > "$shelf/.claude-plugin/marketplace.json" <<'P'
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

# The helper for Codex, which has a catalogue and a manifest of its own. Codex has the user trust these very bytes: nothing here changes with Claude's.
codex=$shelf/codex
rm -rf "$codex"
mkdir -p "$codex/.agents/plugins" "$codex/plugin/.codex-plugin" "$codex/plugin/hooks"
lay_helper notch-hook "$codex/plugin/helper"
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
[ -z "${TO_GIVE_AWAY:-}" ] || seal
codesign --verify --strict --deep -R="$requirement" "$app"
may_automate "$app" || { echo "the app may not ask to control a terminal: scripts/hub.entitlements" >&2; exit 1; }
for helper in "$sparkle/Versions/B/"{Autoupdate,Updater.app} "$shelf/envai/notch-envai" "$shelf/bin/notch-hub" "$plugin/helper/notch-hook" "$codex/plugin/helper/notch-hook" ${servers[0]:+"$shelf/remote/mac/notch-remote"} ${parts:+"$voice_program"}; do
  ! may_automate "$helper" || { echo "only the app may control others, not $helper" >&2; exit 1; }
done
echo "$app"
echo "$plugin"
echo "$codex"
echo "$shelf/envai/notch-envai"
echo "$shelf/bin/notch-hub"
[ ${#servers[@]} = 0 ] || echo "$shelf/remote"

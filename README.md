# Notch Hub

A macOS app that turns the MacBook notch into an interactive hub for what is running on your Mac. It starts with coding agents: live sessions of Claude Code, Codex and Antigravity, and permission requests of Claude and Codex you can answer without looking for the window.

**[notch.layerflow3d.com](https://notch.layerflow3d.com)** shows what it does, with a notch you can try in the browser, and has the download.

[![The closed notch glows orange: Checkout tests, Waiting](site/img/og.jpg)](https://notch.layerflow3d.com)

| Everything at once | Limits of the agents | What the Mac is busy with |
| :---: | :---: | :---: |
| <img src="site/img/hub-overview.webp" width="270" alt="The open hub: a session waits, a build failed, the load of the Mac, limits, sessions"> | <img src="site/img/hub-limits.webp" width="270" alt="Limits of two Claude logins, Codex and Antigravity"> | <img src="site/img/hub-mac.webp" width="270" alt="Processor, heat, memory, power, the busiest programs, Keep Mac Awake"> |

Sessions and figures in the pictures are invented.

**Status:** early. Live sessions are shown, and requests can be answered from the notch once the plugin for Claude Code or Codex is installed. Limits of the agents, the load of the Mac and code hosts have pages of their own.

## Run it

Needs macOS 26 and Xcode 26 or later.

```bash
./scripts/build-app.sh && open dist/NotchHub.app
```

To answer requests from the notch, click "Connect" in the open hub, or turn on Claude or Codex in the settings, under Sessions, where each login has a switch: [docs/connect.md](docs/connect.md). This puts the hub's plugin into the settings of Claude Code or Codex; Codex asks at its next start whether to trust it. By hand, for Claude, it is:

```bash
claude plugin marketplace add "$PWD/dist" && claude plugin install notch-hub@notch-hub-local
```

It works in sessions started afterwards. Without a certificate the plugin knows only the app it was built with, so run `claude plugin update notch-hub@notch-hub-local` after each build. With one, the update is needed only when the hook has changed. A free Apple Development certificate from Xcode will do; its name, with your Apple ID, can be read in the signature of the app:

```bash
security find-identity -v -p codesigning
git config notchhub.identity <SHA-1 of the certificate>
```

To take it all out, remove your servers under Servers and the voice, if you have it, under Voice, turn off Claude and Codex under Sessions, and move the app to the Trash; if you have allowed it to answer envai, also run `envai asker off`. By hand, for Claude: `claude plugin uninstall notch-hub@notch-hub-local`.

Claude Code and Codex on a Linux server or another Mac you reach by ssh can stand in the same list, and ask in the notch: add the server in the settings under Servers. What is put there, and how it is taken away: [docs/remote-sessions.md](docs/remote-sessions.md).

## Give it to somebody

The app for others is one disk image, `notchHubMac_<version>.dmg` ([0.12.1](https://notch.layerflow3d.com/mac/notchHubMac_0.12.1.dmg)), for Macs with Apple silicon and macOS 26. It updates itself: [docs/updates.md](docs/updates.md). It is not notarized, so macOS stops it once, until it is let through under "Privacy & Security" in System Settings. How a version is made: [docs/release.md](docs/release.md).

With a recent [envai](https://github.com/Rubilax84/envai), the hub also shows what envai has put in quarantine and why, and puts it back by a click: [docs/envai.md](docs/envai.md).

Rest the pointer on the notch to open it, click to keep it open. The menu behind "…", or a right click, has "Settings…" and "Quit", and "Show Closed Items" while something you closed is still there. Opening the app once more shows the settings too. Tests: `swift test`.

## In the first version

- Live Claude Code sessions: working, waiting for you, finished, or stopped by an error or a limit (Antigravity too). A click opens the session; in iTerm, Terminal, Ghostty and Warp it chooses the tab, once macOS was told that it may, and never reads or types there: [docs/open-session.md](docs/open-session.md).
- Allow or deny a permission request from the notch. Choose an option when Claude asks a question, and approve its plan: [docs/questions.md](docs/questions.md).
- If you turn it on, the hub says aloud what happens, in a natural voice made on your Mac: who needs you and what for, what is done or has failed, which app loads the Mac. Never a command or a question word for word, and silent during a call: [docs/voice.md](docs/voice.md).
- If you turn it on, a bot writes to you in Telegram while you are away that an agent needs you or has stopped; its question goes with it only if you turn that on too: [docs/phone.md](docs/phone.md).
- With nothing going on, the notch looks like an ordinary notch.
- On an external display, a floating pill in place of the notch.

How it is built: [docs/architecture.md](docs/architecture.md).

Scripts show what they do with `notch-hub show --from backup --id 1 --title "Backup" --progress 0.4`.

Two layers: deep [built-in integrations](docs/integrations.md), Claude first, and a layer through which [outside programs](docs/clients.md) show what they want.

What comes next: [docs/roadmap.md](docs/roadmap.md).

## Your own build

Everything above works from a fork: name your certificate with `git config notchhub.identity`, run `./scripts/build-app.sh`, and `dist/NotchHub.app` is signed with it. Such a build knows no place for updates: fetch the changes and build again. The helpers beside the app are signed ad hoc, and a disk image signed with a certificate of Apple's is not built yet.

The helper for servers is written in Rust. With [rustup](https://rustup.rs) and `rustup target add x86_64-unknown-linux-musl aarch64-unknown-linux-musl x86_64-apple-darwin aarch64-apple-darwin` the script builds it too; no other compiler or linker is needed. Without them the app is built all the same and has no Servers in its settings. Its tests: `cargo test` in `helper`.

The voice needs two libraries and some data that are not in the repository: [docs/voice.md](docs/voice.md#in-the-app). Without them the app is built all the same, and the tests that need them are skipped.

`scripts/release.sh` is for those who give out the versions on the site: it needs keys that are not in the repository.

## Licence

[GPL-3.0](LICENSE): use it, change it, pass it on; whoever passes on a changed version gives its source under the same licence. This covers the helper for servers as well. The app carries [Sparkle](https://sparkle-project.org), under a licence of its own that lies in the app. So do those of the parts of Rust and musl in the helper.

Found a way to make the hub answer wrongly, or to show something other than what will run? Tell it privately, by "Report a vulnerability" under Security, not in an issue.

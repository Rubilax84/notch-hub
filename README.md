# Notch Hub

A macOS app that turns the MacBook notch into an interactive hub for what is running on your Mac. It starts with coding agents: live Claude Code sessions, and permission requests you can answer without looking for the window.

**Status:** early. Live sessions are shown, and requests can be answered from the notch once the plugin for Claude Code is installed. Being tested.

## Run it

Needs macOS 26 and Xcode 26 or later.

```bash
./scripts/build-app.sh && open dist/NotchHub.app
```

Rest the pointer on the notch to open it, click to keep it open, right-click to quit. Tests: `swift test`.

## Planned for the first version

- Live Claude Code sessions: working, waiting for you, finished, failed.
- Allow or deny a permission request from the notch.
- With nothing going on, the notch looks like an ordinary notch.
- On an external display, a floating pill in place of the notch.

How it will be built: [docs/architecture.md](docs/architecture.md).

Two layers: deep [built-in integrations](docs/integrations.md), Claude first, and a layer through which [outside programs](docs/clients.md) show what they want.

What comes next: [docs/roadmap.md](docs/roadmap.md).

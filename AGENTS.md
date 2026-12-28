# Working on Notch Hub

A native macOS app for the MacBook notch. It is a **hub of modules**; coding agents are only the first of them.

Read before changing anything: [docs/architecture.md](docs/architecture.md) (the frame and who may know whom) and [docs/design.md](docs/design.md). For a new module follow [docs/modules.md](docs/modules.md) step by step. What comes next: [docs/roadmap.md](docs/roadmap.md).

- Any part may grow or change. Work behind an interface, keep what is known about an outside app in its adapter, name concrete types only in `App`.
- `NotchShell` and `HubKit` never name a module.
- Safety of answering comes before everything: the hub may fail to answer, it must never answer wrongly.
- Build: `./scripts/build-app.sh`. Tests: `swift test`. Each changed branch has a test. How smooth an animation is, only the user checks, live: no automatic tests of it, and the old ones are disabled (`.onlyByEye`).
- The documents describe what is built. Change them with the code.

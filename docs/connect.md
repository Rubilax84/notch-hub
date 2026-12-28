# Connecting Claude

Status: built.

## What it does

Claude's requests come to the notch only when Claude Code has the hub's plugin. This puts it there by a click instead of a command in Terminal.

- **In the open hub:** a line "Connect Claude" with the button "Connect", as long as no login is connected. A click beside the button opens a page that says what it does and what it changes, with "Not Now", which ends the offer for good. Afterwards the line says "Claude is connected" until the hub is closed. If it fails, it says so and can be tried again.
- **In the closed notch:** a quiet sign until the hub has been opened once after the start, so that a new user finds the offer.
- **In the settings, under Sessions:** a switch for each login, at any time. Turning one off also ends the offer.
- **Not offered:** without Claude Code, without the plugin beside the app, with "Sessions" or "Answer Requests from the Notch" off, or once a login is connected: whoever has several has chosen.

It works in sessions started afterwards. Only the usual login is connected from the hub, the others in the settings.

## How it is built

`LinkFeature` (offer, tile, page) and the settings know only the port `AgentLink`. `ClaudeLink` answers it with Claude Code's own commands: `plugin list --json`, `plugin marketplace add`, `plugin install`, `plugin update`, `plugin uninstall`, `plugin marketplace remove`. `ClaudeProgram` starts Claude for a login, for this and for the limits.

- **The hub never writes or reads Claude's settings.** Claude does, by its commands, and tells how it stands.
- **Connected** means: on for the whole login, without an error, and of the version that lies beside this app. A command that ended well is no proof; the list is asked again afterwards.
- **Where the plugin lies:** Claude Code 2.1.358 reads it in place, from the folder of the app. A new version of the app needs nothing more. A Claude that keeps a copy is told to update it. When the app has moved, or its folder is gone, it is offered again, and connecting leads the old catalogue to the new place.
- **Only folders with Claude's `.claude.json` count as logins.** Claude would make any other folder its own by being asked about it.
- One change at a time for each login. A look that began before a change does not undo it.

## Cost and safety

- One look for each login at the start of the app and whenever the settings window is turned to: about 0.3 s of a program each, one after another, nothing over the network. Connecting takes about a second. No timer.
- Nothing is changed without a click. The plugin only brings requests to the notch; what may be answered there is the matter of [architecture.md](architecture.md).
- The plugin is run by Claude from the app's folder. Whoever may write there could change it; the installer puts it into `/Applications/Notch Hub`, which belongs to the system.

## Known gaps

- Claude Code installed while the hub runs is offered at the next start, or once the settings are opened.
- A login managed by a company may refuse plugins. Then connecting fails, and the hub cannot say why.

## Tests

`swift test --filter 'ClaudeLinkTests|LinkFeatureTests'`: a script stands in for Claude. `NOTCH_LIVE=<folder of build-app.sh> swift test --filter LiveClaudeLink` does it with the real one, in a settings folder of its own.

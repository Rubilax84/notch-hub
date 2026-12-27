# Limits of the agents

Status: design, for version 1.1.

## What is shown

- **Open notch:** under the sessions, one line for each agent and profile: its name, a thin bar for the short window and one for the week, the percentage used, when it starts anew. Those nearest to their limit come first.
- **Closed notch:** nothing while there is enough. From 90% a small gauge, below a request and a waiting session in importance. It never opens the notch.
- Colour comes in only near the limit; the percentage and the symbol say the same without it.
- An agent that gives no figure is left out. A figure keeps its age ("20 min ago"), and one whose window has already started anew is not shown as current.

## Where the figures come from

**From the agents themselves. envai is not needed**: most people will not have it. Looked up on 2026-12-27; built sources are still to be tried one by one.

| Agent | Own source | Weak point |
| --- | --- | --- |
| Codex | `account/rateLimits/read` of `codex app-server`; the same figures also stand in its session files | The app server is marked experimental |
| Antigravity | `agy usage` | Its output has not been tried yet |
| Claude | `rate_limits`, which Claude Code hands to a status line command after the first answer of a session | Only with a subscription, and only where a status line runs: the desktop app is to be checked. The user may have a status line of their own |

- **Claude's status line is set only with the user's consent**, for each profile. One that is already there is kept: ours passes the input on to it and prints what it prints. Without consent there is no Claude line, and the settings say why.
- **The hub never takes Claude's login** to ask Anthropic itself: a token is not ours to read.
- **envai, where it is installed, is one more source:** `envai limits --json` gives all agents and profiles at once, Claude's without a status line. For each agent and profile the freshest figure wins.

Port `LimitSource` in `Core`, one adapter for each source (`CodexLimits`, `AntigravityLimits`, `ClaudeLimits`, `EnvaiLimits`), one type that picks the freshest, view `LimitsFeature`. A missing agent or a missing envai means one source less, never an error. No sources: the section is not there.

## Performance and security

- Commands (`codex`, `agy`, `envai`) may go to the network, so none runs on a timer: only when the list is opened and the figures are older than 5 minutes, and once after a session finishes, never twice at once, each with a time limit. Claude's figures come by themselves.
- The gauge of the closed notch lives on those same figures, so it can be late.
- Each command uses its own login; the hub sees neither logins nor tokens. Figures stay in memory.

## Tests

Each source: present, missing, failing, hanging, broken output. No envai; envai alone; both, with either the fresher. A status line that was there before keeps its output. A window that has started anew; 89, 90 and 100%; two openings in a row make one call.

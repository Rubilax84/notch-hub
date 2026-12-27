# Limits of the agents

Status: design, a module by [modules.md](modules.md), for version 1.1.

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
| Claude | `claude -p "/usage"`, with `CLAUDE_CONFIG_DIR` for each profile. Tried with 2.1.358: the 5-hour window, the week and the week of a single model, no model call, no cost, about 5 s | The figures are text for people, so the wording may change. Needs the `claude` command: a Mac with the desktop app alone is to be checked |

- **The hub asks the agent, not the agent's server.** Claude Code itself signs in and asks Anthropic; the hub reads only the answer. It never takes Claude's token: Anthropic does [not allow](https://code.claude.com/docs/en/legal-and-compliance) other developers to collect, store or pass on Claude.ai credentials, and a token opens far more than the limits.
- Text that does not match what is expected gives no figure, never a guessed one.
- To check when it is built: the call must not show up as a session in the notch, start the user's hooks or leave a transcript.
- The status line of Claude Code gets the same figures as JSON (`rate_limits`). It is kept in reserve, since it means changing the user's settings.
- **envai, where it is installed, is one more source:** `envai limits --json` gives all agents and profiles at once, in one call. For each agent and profile the freshest figure wins.

Port `LimitSource` in `Core`, one adapter for each source (`CodexLimits`, `AntigravityLimits`, `ClaudeLimits`, `EnvaiLimits`), one type that picks the freshest, view `LimitsFeature`. A missing agent or a missing envai means one source less, never an error. No sources: the section is not there.

## Performance and security

- Commands (`claude`, `codex`, `agy`, `envai`) may go to the network, so none runs on a timer: only when the list is opened and the figures are older than 5 minutes, and once after a session finishes, never twice at once, each with a time limit.
- The gauge of the closed notch lives on those same figures, so it can be late.
- Each command uses its own login; the hub sees neither logins nor tokens. Figures stay in memory.

## Tests

Each source: present, missing, failing, hanging, broken output. No envai; envai alone; both, with either the fresher. Claude's text in an unknown wording. A window that has started anew; 89, 90 and 100%; two openings in a row make one call.

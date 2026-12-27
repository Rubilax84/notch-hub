# Limits of the agents

Status: design, for version 1.1.

## What is shown

- **Open notch:** under the sessions, one line for each agent and profile: its name, a thin bar for the short window and one for the week, the percentage used, when it starts anew. Those nearest to their limit come first.
- **Closed notch:** nothing while there is enough. From 90% a small gauge, below a request and a waiting session in importance. It never opens the notch.
- Colour comes in only near the limit; the percentage and the symbol say the same without it.
- An agent that gives no figure is left out. A figure keeps its age ("20 min ago"), and one whose window has already started anew is not shown as current.

## Where the figures come from

`envai limits --json` gives them for Claude, Codex and Antigravity: used share, length and reset time of each window, for every profile. Checked on 2026-12-27: all three agents answer, but the shapes differ (`five_hours` and `week` for some, a list of windows for others), so an adapter brings them to one.

- Port `LimitSource` in `Core`, adapter `EnvaiLimits`, view `LimitsFeature`. The agents screen and the shell do not know about envai.
- Without envai on the Mac the section is not there. When the command fails or takes too long, the last figures stay with their age.

## Performance and security

- envai asks Anthropic over the network and starts `agy`, so it is not called on a timer. It runs when the list is opened and the figures are older than 5 minutes, and once after a session finishes, never twice at once, with a time limit.
- The gauge of the closed notch lives on those same figures, so it can be late.
- envai uses the logins; the hub sees neither them nor a token. Figures stay in memory.

## Tests

Both shapes; an agent missing; no envai; a failure, a hang, broken JSON; a window that has started anew; 89, 90 and 100%; two openings in a row make one call.

# Limits of the agents

Status: built, a module by [modules.md](modules.md), for version 1.1.

## What is shown

- **Tile, half as wide as the hub:** two rings for each agent and login, outside the week, inside the short window, with the percentage of the fuller one and a name: the login's, or the agent's where it has only the usual one. Beside "Limits" stands "used", for a percentage alone may as well be what is left. Those nearest to their limit come first, four at most, in two columns (`TwoColumns`: the second begins in the middle, or earlier where a name needs it, so that none is cut for nothing), then "2 more" in the corner. If a figure is old, its age stands there instead, that of the oldest.
- **Page:** a tile for each agent and login with every window it has told of, also those of single models: a bar, the percentage and when it starts anew. A figure that is old tells its age. Over the first figures stands "used".
- **A session that a limit has stopped** says when it can go on ([design.md](design.md)): `LimitsStore.end(ofUsedUp:)`, by the agent and the login of the session, handed over in `KnownLimits`. Only a used-up limit for all models counts. Of a session on a server, or in a folder that several logins share, the login is not known, and nothing is said.
- **Closed notch:** nothing while there is enough. From 90% a small gauge, below a request and a waiting session in importance. It never opens the notch, and it is gone once its window has started anew, or once the hub has been open with it: nothing can be done about a limit, and for days it would stand before agents at work. It comes again only when another limit gets there, or this one has begun anew and is near its end once more. In the open hub it stays as it is.
- **Only the ring that is near its limit changes its colour**, yellow from 90% and red at 100%; the percentage says the same without it. It reads 100% only when nothing is left. Otherwise an agent has its own colours (`AgentColors`); one that is not known there, and every further login, gets a pair by its name, always the same.
- **Several limits of one kind** (Claude's week for all models and the one of a single model, Antigravity's two groups of models): the rings and the gauge show the fullest, the page all of them, with the names of their models.
- An agent that was asked and gave no figure stands behind the others with empty rings and "No figures", in the tile a dash where there are three or more (`LimitsStore.mute`): left out, it looked as if the figure of another were its own. One without limits is left out. A figure older than 5 minutes tells its age, one whose source does not tell says "age unknown", and one that is 5 hours old is dropped: a short window is another one by then. A window that has started anew is not shown.
- When the figures could not be had, one quiet line says so. The tile is not there where no agent can be asked, and where all have answered and none of them has a limit, as with a key in place of an account.

## Where the figures come from

**From the agents themselves. envai is not needed**: most people will not have it. The hub asks the agent, not the agent's server: the agent signs in and asks, the hub reads only the answer. It never takes a token: Anthropic does [not allow](https://code.claude.com/docs/en/legal-and-compliance) other developers to collect, store or pass on Claude.ai credentials, and a token opens far more than the limits.

All three were tried for real on 2026-12-27, and their figures agreed with those of envai.

| Source | What is started | Good to know |
| --- | --- | --- |
| `ClaudeLimits` (2.1.358) | `claude -p /usage --output-format json --no-session-persistence --safe-mode --tools ""`, once for each login, with `CLAUDE_CONFIG_DIR` for all but the usual one | No model is called. The figures are text for people in the zone we ask for (`TZ=UTC`), and only the exact wording is taken. A window that has not begun has no line: five hours after the last word to Claude only the week is told. Only logins with an account are asked, by `oauthAccount` in `.claude.json`; its `cachedUsageUtilization.fetchedAtMs` tells how old the answer is, for with `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` Claude repeats an earlier one |
| `CodexLimits` (0.180.0) | `codex app-server`, asked for `account/rateLimits/read` | Marked experimental by OpenAI. Taken over the session files: it answers in half a second, from the server, with both windows, while a session file is as old as the last session. It has to be ended from here: it ends by itself only without having answered. Only the usual `~/.codex` |
| `AntigravityLimits` | `agy --log-file=/dev/null usage --json` | JSON with a share that is *left*. One login for the whole Mac |

- **For each agent and login the freshest figure wins.** One without an age never wins over a dated one, and is shown only while there is no other.
- **Only an agent that somebody works with is asked:** one with a session in the last 30 days, by the rule that also decides whether it is offered to be connected (`RecentUse` in `Programs`). Each says it by what it leaves behind: Claude by `history.jsonl` or a file of a session in `projects`, for each login; Codex by the folder it makes for each day; Antigravity by its files in `conversations`. Only names and dates are looked at. To be asked for the limits leaves none of these, so an agent does not stay in use because of us. Nor does anybody who never used one find its folder there.
- **To have no limits is an answer** (`LimitAnswer.told([])`), to fail is none (`.silent`). Codex says the first with the error -32600, when it has a key in place of an account or nobody is signed in. What is not understood counts as a failure.
- Text that does not match what is expected gives no figure, never a guessed one.
- **The asking Claude is not a session.** It writes `sessions/<pid>.json` for a second in spite of `--no-session-persistence`. The list of sessions leaves out every Claude that the hub has started itself, also through envai.
- **envai was tried as a fourth source and left out.** It told nothing that the agents did not, lacked two windows, asked the same agents a second time, and version 0.50.0 uses Claude's login itself. It can come back as one more adapter.
- The status line of Claude Code gets the same figures as JSON (`rate_limits`). It is kept in reserve, since it means changing the user's settings.

## How it is built

```mermaid
flowchart TD
  App --> Feature[LimitsFeature] --> Limits
  App --> Adapters[ClaudeLimits, CodexLimits, AntigravityLimits] --> Limits
  Adapters --> Programs
```

- `Limits` has the rules and the port, `LimitSource`: which questions there are now, each of one program. It is a target of its own and not a part of `Core`, which is about sessions and answers and changes for other reasons. `LimitBook` keeps the freshest figure of each owner, `LimitSurvey` asks a few programs at a time.
- `LimitWarnings` knows which limits near their end the closed notch has still to tell of.
- `LimitLedger`, in the feature, is the book and beside each of its lines all windows of the reading it was made of, since a `LimitLine` has only the fullest of each kind.
- `Programs` finds a program and asks it something. It knows no agent.
- An adapter knows one program and its format. Another agent is one more adapter and one line in `App/LimitsModule.swift`.
- `App` hands Claude's folders to `ClaudeLimits`, from the same search that the list of sessions uses. To depend on `ClaudeAdapter` for them would bring sockets and hooks along.
- The opening of the hub and the views only request figures. `run` asks, so closing the hub does not break an asking off; its time limit does, or turning the module off.

## When it asks

- When the hub is opened, also where the tile is not there, and the last asking was 5 minutes ago or more, or a window has started anew since. Where none of them could tell anything, as before the network is there, 30 seconds are enough. While the tile or the page is on the screen it is asked again every 5 minutes (`LimitPace`). Never while the hub is closed, never twice at once, at most three programs side by side. The figures from before stay meanwhile, and each answer is shown as it comes.
- The gauge of the closed notch lives on those same figures, so it can be late: whoever does not open the hub is not warned.
- **Nothing is repeated.** One wait is held while there are figures: until the next moment at which one of them passes away. It starts no program. The time the Mac sleeps counts, so what passed meanwhile is put right on waking.
- Which agents are here is looked up when the module starts and at every asking. Where there was none at all, the next opening of the hub looks again.
- Asking once more after a session ends would keep the gauge fresher, and would tie this module to the sessions. It could come through the frame: `ModuleHub` would tell all modules that something in another one is over, without saying what, and this one would treat it like an opening.

## Performance

Measured on 2026-12-27. Closed: no program, one sleeping task. Each opening after 5 minutes, and every 5 minutes while the hub stays open:

| | Takes | Of the processor |
| --- | --- | --- |
| Claude, for each login | 1.4 to 2.9 s | 0.9 s |
| Codex | 0.5 to 0.6 s | not measured |
| Antigravity | 2.4 to 3 s | 0.4 s |

To look which agents are here takes about 9 ms, off the main thread. Time limits: 30 s for Claude, 15 s for Codex and Antigravity.

## Security

- No token, Keychain entry or file of credentials is read, asked for or logged. Of `.claude.json` two things are taken: whether there is an account, and the date of the last figures.
- A program gets little of the environment: home folder, user, language, proxies and certificates. A key that lies in the hub's own environment is not handed on, no file of the hub stays open in it, and it works in an empty folder that is removed afterwards.
- It is ended with everything it has started, also with what has left its process group or session: when it has answered, is too slow, prints more than 1 MB, or the module is turned off. These are found by who started them, which the kernel keeps (`Descendants`), and by the folder made for this one question; that takes about 2 ms. Nothing that ran before the program can be hit, whatever the search says (`Kinship`). Only a daemon goes on: one that has left the group and the folder, and whose starter was over before. If the hub itself is killed meanwhile, a program that hangs goes on.
- Programs are looked for in `PATH`, then where installers put them: the usual folders of the home folder, Homebrew, `nvm`, and last pnpm, yarn, mise, asdf, fnm and nix (`LocalPrograms`). A program that is started is given the same places in its `PATH`, after the system's own, so that one written for `node` finds it. Whoever can write there can already run anything as this user.
- Figures stay in memory. What a program complains of is not read. The gauge tells aloud the agent and the percentage, not whose login it is.

## Open

- A Mac with the Claude app alone: without the `claude` command there is no figure for Claude.
- Antigravity's versions before 1.5, and logins of Codex in other folders, which are not asked.

## Tests

`swift test --filter 'LimitsTests|LimitSourcesTests|LimitsFeatureTests'`: scripts stand in for the agents. Each source: present, missing, failing, hanging, broken output. The freshest of several, in either order. Claude's text in an unknown wording. A window that has started anew; 89, 90 and 100%; two openings in a row make one asking. An agent out of use, one without limits, one that fails.

By hand: `NOTCH_LIVE=1 swift test --filter LiveLimits` asks the real programs and prints the figures, `NOTCH_PICTURES=<folder> swift test --filter LimitPictures` draws the tile and the page in the real shell.

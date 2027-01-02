# envai: its quarantine in the notch

Status: built, a module by [modules.md](modules.md). It needs an envai that knows `watch --json` and `asker`, newer than 0.50.0. With an older one, or none, the module is not there; without any, the settings say so under Plugins.

[envai](https://github.com/Rubilax84/envai) reads what coding agents read by themselves and moves away what could make them do harm. Until now it told of that in a macOS notification, and only a person at a terminal could put something back.

## What is shown

- **When something is moved** the hub opens with a card, as for a request of Claude: what is wrong, what that could do to you in plain words, the line it was found in, what to do when you are not sure, where it was, and every file that will be trusted. "Leave It There" or "Put Back and Trust". Several come one after the other. A card stands for 60 s; the thing stays in quarantine and in the closed notch.
- **When a file keeps an agent from starting** the agent waits, and the hub opens with a card: which agent, where, each file with what is wrong in it. "Don’t Start" or "Trust and Start". Only for an agent that you start in a terminal. On Ctrl+C there, or after 70 s without an answer, the card goes and the start is stopped as without the hub. Whoever is away is told of it [on the phone](phone.md), if they want that: whose start it is, never what was found.
- **Closed notch:** a yellow shield with the number of things you have not looked at. Also for something dangerous that envai only tells of.
- **Tile:** one line, how many and the latest. Not there when there is nothing. The cross on it, "Mark as Seen", takes it out of the hub until something new is in quarantine; then all of it is there again. envai is told nothing of that, and "Show Closed Items" in the menu of the hub brings it back at any time. `envai watch` in Terminal lists it too. The settings keep the ids, and the places of what was left.
- **Page:** everything in quarantine, the latest first, each unfolding to the same as the card; and what envai left in place, with why.
- **Deleting for good is not offered.** It cannot be undone and is never urgent. The page names the command for each: `envai watch forget <id>`.

The explanations are envai's, one for each of its rules, so the terminal and the notch say the same.

## Turning it on

The list works by itself. To be asked and told here, the user allows it once in a terminal, with a command that the card has a button to copy:

```
envai asker on '<folder>/envai/notch-envai'
```

`build-app.sh` puts that helper beside the app, or inside of the one that others get. envai keeps a copy of its own of it. It then counts as the user's word for both: putting back, and trusting a file at a start. It has to be allowed again only when the helper itself changes, and without a certificate after every build of the app.

## How it works

| Target | What it does |
| --- | --- |
| `Quarantine` | What a thing in quarantine is, and `QuarantineKeeper`, whoever keeps it |
| `EnvaiAdapter` | Starts envai, reads its JSON, and answers it (`AskingDoor`, `StartDesk`) |
| `QuarantineFeature` | Store, card, tile, page |
| `notch-envai` | The helper that envai starts: carries a question to the app and the answer back |

1. A change in envai's quarantine, or a notice from envai, has the hub ask `envai watch --json`. The hub never touches envai's files.
2. A click starts `envai watch restore <id>`. envai has no terminal there, so it asks its asker, the helper, which asks the hub.
3. The hub answers yes only if the question is about the very thing that was clicked, equal in every part and in envai's digest, and only once. envai then looks again whether the files are as they were, and puts it back.

A start goes the other way round. envai has stopped it and asks by itself; `StartDesk` keeps the line open until the click, and `StartStore` shows the card. After a yes envai trusts the files as it had read them and reads everything once more, so a file changed meanwhile stops the start again.

## Security

- **A question about a start comes unasked**, so it is kept rare and hard to misuse: envai asks only where a person is at a terminal, the hub takes one at a time and turns the next away, and the yes is dead until the text has been read to its end. An agent that fakes a terminal can bring the card up, as it can fake one for envai's own question.

- **An agent can run `envai watch restore` too.** Then the question reaches the hub without a click, and is denied at once. No card appears: a card that an agent can call up at will would be pressed by mistake one day.
- **The helper talks only to the hub.** It checks the code signature of the listening app before it sends anything, as `notch-hook` does. What the app has to be is written into the program itself, under its signature, for envai runs its copy from a folder of its own.
- **Only what was read is allowed:** the button works when the end of the text has been on the screen, and is dead for 0.4 s after anything on the card or the page has moved.
- What comes from a file is spelled out by `visible`, so that hidden characters are seen.
- A notice is taken from envai only while a display has room for the hub. Otherwise envai shows it itself.
- A door of its own (`NotchHub/envai`): nothing here touches the way of Claude's requests.
- Accepted: a program that may control the Mac (Accessibility) can click here, as it can in a terminal.

## Cost

Nothing repeats. envai is asked at the start, when its quarantine changes, and when the tile or the page is opened; each time it runs for some tens of milliseconds.

## Tests

`EnvaiAdapterTests`, `QuarantineFeatureTests`. The whole way with a real envai in a home folder of the test's own: `NOTCH_ENVAI=<path of envai> swift test --filter RealEnvai`.

## Not there yet

In an editor, or wherever there is no terminal, a stopped start is not asked about: how long editors wait for an agent has not been measured.

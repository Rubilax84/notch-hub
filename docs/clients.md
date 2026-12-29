# Clients: the layer for outside programs

Status: built. The Swift package is not.

## Two layers

| | Built-in integration | Client |
| --- | --- | --- |
| Where it lives | Inside the hub, as modules of its own | In the outside program |
| Who knows whom | It knows the app deeply: formats, folders, actions | The program knows the hub, the hub does not know the program |
| What it can do | Its own screens, answering requests, opening a session | Show activities made of the hub's blocks, get presses back |
| Example | Claude, Codex, Antigravity | envai, an app for print jobs, any script |
| Described in | [integrations.md](integrations.md) | here |

**An integration is built in only for a reason:** it takes decisions that must be safe, needs a screen of its own, or the app cannot be taught to know the hub. Everything else is a client.

## The principle of this layer

**The hub knows no outside program. The program knows the hub.** The hub does not look for it, read its files or know how to draw it. The program finds the hub, connects, and says what to show and how. The hub offers the place, the look and the rules.

It is what Live Activities are to an iPhone: the system owns the Dynamic Island, the app owns its content.

| The app decides | The hub decides |
| --- | --- |
| What to show, and when to begin, change and end it | Whether there is room, and who is seen first |
| The layout of its closed and open view, from the hub's blocks | How a block looks: type, colour, glass, motion |
| What its buttons mean | On which display, and when the notch opens |

## How an app finds the hub

The socket `~/Library/Application Support/NotchHub/clients/hub.sock` is there while the hub runs, in a folder that only the user can enter. Without it the app goes on by itself. An app may offer to open the hub (`com.rubilax84.notchhub`), and must not open it unasked.

**An app must work the same without the hub.** The hub must work the same without the app. Neither waits for the other.

## Messages (version 1, not yet promised to stay)

**One connection, one question, one answer.** Nothing has to be kept open but by an app that waits for a press. Each message is a frame: a byte with 1, a byte with the kind (1 question, 2 "received", 3 answer), four bytes with the length, the highest first, then JSON of 16 KB at most. "Received" has no content and comes before the answer.

```json
{ "version": 1, "from": "Print Farm", "show": {
    "id": "print-42", "title": "Headphone stand", "detail": "Printer 1", "state": "working", "progress": 0.82,
    "values": [["Left", "12 min"], ["Material", "PLA"]], "buttons": [["pause", "Pause"], ["open", "Open"]],
    "symbol": "printer.fill", "ttl": 60 } }
```

| Message | Answer |
| --- | --- |
| `show`: begins an activity, or takes the place of the one with this id | `{"status":"shown"}`, or `asked` while the user has not decided about the app: go on as if it were shown |
| `"end": "print-42"` | `ended` |
| `"wait": "print-42"`: is answered when a button is pressed | `{"status":"pressed","button":"pause"}`, or `ended` when the activity is over |
| any of them | `{"status":"refused","why":…}`: `notAllowed`, `tooMany`, `tooOften`, `notUnderstood` |

- **Needed:** `id`, `title`. **State:** `working` (if none is given), `waiting`, `finished`, `failed`. **Symbol:** a name of SF Symbols; one that is not there is replaced by that of the state.
- **The end** is a message or the end of `ttl` in seconds: 60 if none is given, 3600 at most. A crashed app leaves nothing behind; one that goes on shows its activity again in time.
- **Presses** made while the app is not waiting are kept, four at most. After each the app waits anew. A button takes no click for 0.4 s after something on the tiles has moved.
- **Unknown fields are ignored**, so that a later version can have more.

## Ways in

1. **The command `notch-hub`**, for scripts. It is in the app, `Notch Hub.app/Contents/Resources/bin/notch-hub` (a build of one's own: `dist/bin`), can be copied or linked anywhere, and speaks only to the hub it was built with. `notch-hub help` says how it is used. Without the hub it says "no hub" and ends well. `wait` prints the id of the button, or nothing.
2. **The socket**, for an app.
3. **A Swift package**, when a first Mac app asks for it. Not there yet.

## What is seen

- **A tile for each activity**, waiting ones first, then failed, working, finished. It names the app it belongs to on every tile.
- **In the closed notch:** the symbol, the percentage, and the strip below the camera ([design.md](design.md)). The strip has the title and the state in a word ("Waiting", "Failed", "Done"), or the percentage while it goes on. What has failed or finished counts there until the hub was open, and lights the edge up once each time it comes to that state. A click on the words opens the hub.
- **A question for each new app**, as a quiet tile: "Show Print Farm in the notch?". What it shows meanwhile is kept back. Settings, Programs, has a switch for each.

## Trust

- **An app is known by its signature** if Apple vouches for its certificate; its name is then taken from its own bundle, whatever it says in `from`. Anything else, every script included, is known by the name it gives and marked "not verified": any program can give the same.
- **It cannot open the notch**, nor show pictures, colours or links of its own. Text is one line, cut to its room, with characters that cannot be seen spelled out (`VisibleText`).
- **Allow and Deny of an agent's request are not reachable from here.** They have a socket, a page and rules of their own. A press on a tile only tells the app that made it.
- **Limits:** 3 activities of one app, 8 in all, 10 messages a second of one app, 3 new apps to decide about, 32 connections. Over the limit one app is refused, the others notice nothing.
- Local only: nothing listens on the network. The hub writes down only which apps may show something.

## Known gaps

- A script that runs in a signed interpreter and speaks to the socket itself is taken for that interpreter: allowing it allows every script in it. By the command each script has its own name.
- Nothing tells an app that the user has turned it off but the answer to its next message.

## SOLID

- **S** The hub arranges, a client describes.
- **O** A new app changes nothing in the hub, not even a list.
- **L** Every client is held to the same contract tests.
- **I** An app that only shows a number sends `compact` and nothing else.
- **D** Both sides depend on the contract, neither on the other.

`Activities` has what an app may say, the board with its limits and the ports (`ClientDoor`, `ClientChoices`); `ClientGateway` reads and writes the messages over `Transport`; `ActivitiesFeature` has the store, the presses (`PressDesk`) and the tiles; `KnownClients` in `App` keeps the choices. The hub knows a module "Programs" and nothing more.

**Cost:** nothing while nobody speaks: no timer but the one for the next `ttl`. A message takes about a millisecond, the check of a signature some more.

**Tests:** `ActivitiesTests`, `ClientGatewayTests` (with the command and a real socket), `ActivitiesFeatureTests`.

## First users

A build script and an app for print jobs (progress, new orders). The messages stay marked as unstable until two of them are served well.

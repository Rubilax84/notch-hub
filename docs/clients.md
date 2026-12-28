# Clients: the layer for outside programs

Status: design. Built after version 1.

## Two layers

| | Built-in integration | Client |
| --- | --- | --- |
| Where it lives | Inside the hub, as modules of its own | In the outside program |
| Who knows whom | It knows the app deeply: formats, folders, actions | The program knows the hub, the hub does not know the program |
| What it can do | Its own screens, answering requests, opening a session | Show activities made of the hub's blocks, get presses back |
| Example | Claude; later Codex and Antigravity | envai, 3MF Gallery, LayerFlow3D, any script |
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

1. A fixed socket under `~/Library/Application Support/NotchHub/`. It is there: the hub runs.
2. The bundle id: the hub is installed, but closed. An app may offer to open it, and must not open it unasked.
3. Neither: the app goes on without it.

The first message is a greeting both ways. The hub answers with its version, the blocks and limits it supports, and the displays it is on, so an app never guesses.

**An app must work the same without the hub.** The hub must work the same without the app. Neither waits for the other.

## An activity

What an app shows is an **activity**. It begins, is updated and ends.

```json
{ "version": 1, "begin": "print-42", "ttl": 60,
  "compact":  { "leading": { "symbol": "printer.fill" }, "trailing": { "text": "82%" } },
  "expanded": [
    { "title": "Headphone stand", "detail": "Printer 1" },
    { "progress": 0.82 },
    { "values": [["Left", "12 min"], ["Material", "PLA"]] },
    { "buttons": [{ "id": "details", "title": "Details" }] } ],
  "importance": "working" }
```

- **Blocks:** title, text, progress, gauge, values, list, symbol, buttons. The app picks and orders them. An unknown block is left out and named in the answer.
- **`compact`** is what stands at the camera; without it the activity is seen only in the open notch.
- **A press comes back** down the same connection as `{ "pressed": "details", "in": "print-42" }`. The app acts, the hub does not know what it means.
- **The end** is a message, the end of `ttl`, or a closed connection. A crashed app leaves nothing behind.

## Three ways in, one contract

1. **The socket**, for an app that keeps a connection.
2. **The command `notch-hub`**, for scripts: `notch-hub show --id build --title "Build" --progress 0.4 --ttl 60`. Without the hub it ends with success and does nothing.
3. **A Swift package**, for Mac apps, when a first one asks for it.

## Trust

- The user is asked once for each app: "Allow *Name* to show in the notch?". Settings turn each one off.
- An app is known by its code signature; a script only by the name it gives, marked as not verified.
- **The open view always names the app it belongs to.** No client can pass for another or for the hub.
- **Allow and Deny of an agent's request are not a block.** They belong to built-in integrations, have a channel of their own and a look that no block can copy.
- A client cannot open the notch by itself. The user can grant that to one app, for `waiting` only.
- No HTML, scripts, pictures or colours of its own. Text is text; invisible characters are spelled out by the same rule as in requests (`visible` in `VisibleText`).
- Limits on activities, blocks, text length and updates a second. Over the limit one client is refused, the others notice nothing.
- Local only: nothing listens on the network.

## Who is seen in the closed notch

A request, then `waiting`, `failed`, `working`, `finished`; among equals the latest. One at a time, since there is room for one.

## SOLID

- **S** The hub arranges, a client describes.
- **O** A new app changes nothing in the hub, not even a list.
- **L** Every client is held to the same contract tests.
- **I** An app that only shows a number sends `compact` and nothing else.
- **D** Both sides depend on the contract, neither on the other.

`Core` gets `Activity` and its rules; `ClientGateway`, a new target, holds connections and checks messages, over the frames of `Transport`; `ActivitiesFeature` draws the blocks. `NotchShell` does not change.

## First users

envai (limits), a build script, 3MF Gallery and LayerFlow3D (print progress, new orders). The contract stays marked as unstable until two of them are served well.

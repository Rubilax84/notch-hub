# External data: how another app shows something in the notch

Status: design, for after version 1. Integrations ([integrations.md](integrations.md)) are how the hub reads an app it knows. This is the other way round: an app the hub has never heard of sends what it wants shown.

## In short

An app sends a **card**: data, not a view. The hub draws it in its own style. The app needs no library:

```bash
notch-hub show --id nightly-build --title "Nightly build" --state working --progress 0.4 --ttl 60
notch-hub hide --id nightly-build
```

The command is a thin client of a local socket. An app that sends often keeps one connection open and writes the same JSON there.

## The card

| Field | | Meaning |
| --- | --- | --- |
| `id` | required | The same id updates the card instead of adding one |
| `title` | required | One line |
| `detail` | | A second line |
| `state` | | `info`, `working`, `finished`, `failed`, `waiting` |
| `value` | | A short text on the right: "12 min", "3 orders" |
| `progress` | | 0 to 1 |
| `symbol` | | The name of an SF Symbol; an unknown one gets the default |
| `link` | | Opened on a click |
| `ttl` | required without an open connection | Seconds until the card goes, unless it is sent again |

A message carries `version`. Unknown fields are ignored, so newer apps work with an older hub. The answer says whether the card is shown, waits for permission or was refused, and why.

**Nothing stays for ever:** a card goes when its time runs out or its connection closes. A crashed app leaves no stale data.

## What a card may not do

- **Look like a permission request.** Allow and Deny belong to agent requests. There are no buttons of its own, only a click that opens the link.
- **Open the notch.** It changes the closed notch at most. The user can let one source open it for `waiting`.
- **Bring its own look:** no HTML, scripts, pictures or colours.
- **Flood:** limits on cards for each source, on text length and on updates a second. Only the latest state is drawn. The source over the limit is refused, the others are not touched.

## Who may show

- A source is asked about once: "Allow *Name* to show data in the notch?". Until then its cards are not shown. Settings list the sources and can turn each off.
- An app is known by its code signature. A script has none: it is listed under the name it gives, marked as not verified.
- A link must be `https` or a scheme that the sending app itself has registered. A script may use `https` only. The target is shown on hover.
- Text is shown as text; control and invisible characters are made visible, as in requests.
- The socket is a separate one, with its own limits. **It never shares a channel with answering**, so a fault here cannot reach a permission request.
- Local only: nothing listens on the network.

## Where it fits

- `Core` gets a `Card` and a port `CardSource`. `Integration` gets one more optional port, `cards`.
- A new target, `Publishing`, takes the messages, checks them and offers them as a `CardSource`. It reuses the frames of `Transport`.
- A new target, `CardsFeature`, draws them. `NotchShell` does not change.
- With several features the closed notch shows the most urgent: a request, then `waiting`, `failed`, `working`, `finished`.

Without the hub, `notch-hub show` ends at once with success and does nothing, so a script never breaks because the hub is closed.

## First users

envai (limits), a build script, 3MF Gallery and LayerFlow3D (print progress, new orders). If two of them are served well, the format is right; until then it is marked as unstable.

## To decide then

- Whether a card may come from another machine, such as a server. It would need keys and a network path: not in the first version.
- Whether a small Swift package is worth it beside the command.

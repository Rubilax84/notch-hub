# Sessions on other computers over SSH

Status: the way an answer travels is proved (below). Nothing of it is in the app yet.

## What it will do

A Claude Code that runs on a server stands in the same list as those on this Mac, with the name of the server. Its permission requests come to the notch and are answered there. Where the connection is lost, Claude asks in its terminal, as it does without the hub.

The user names a server in the settings; nothing is looked for or connected without that. The hub says what it will put there, and takes it away again when the server is removed.

## How it is to be built

```
Claude on the server -> hook -> socket in a closed folder -> helper == ssh == hub on the Mac
```

- **The hub starts `ssh` itself** and speaks with the helper over its input and output. So nothing listens on the Mac, the server needs no way to reach it, and no forwarding has to be allowed on the server. Jump hosts, keys and the agent are those of the user's own `~/.ssh/config`; the hub reads no key and never answers a question for a password (`BatchMode`).
- **The helper lives as long as the connection.** It keeps a socket for the hooks in a folder only the user can enter, and checks who connects. When the connection ends it ends, and every hook that waits is told nothing.
- **A hook that is told nothing prints nothing.** Then Claude goes on asking by itself.
- **Each request has a number made on the server for once.** An answer to one that was answered, taken back or never asked is refused, and the hub is told so.
- For the hub this is one more `SessionSource`, `RequestSource` and `ReplyChannel`. What a request means is read by the same dialect of Claude, on the Mac. A target of its own holds the servers and their rules, an adapter knows `ssh`.

## Security

- **The server is not trusted.** What it sends is read with the same limits as anything from outside. Its name on the card comes from the settings, never from the server. An answer goes back only by the connection its request came from, so a server can deceive only about itself.
- Whoever runs as the same user on the server can ask in Claude's name, as on the Mac.
- "Always allow" is not offered there either.

## Performance

One `ssh` for each server, one short process for each request. Nothing is asked in rounds but a sign of life every few seconds.

## What was proved

2026-12-29, Claude Code 2.1.358 on Debian in a container, through a real `sshd`, with throwaway scripts for the helper and the hub and a stand-in for the model.

| Case | What happened |
| --- | --- |
| Allow on the Mac | The command ran |
| Deny on the Mac | It did not, Claude was told why |
| The connection is cut while Claude asks | Nothing ran; Claude's own question stayed open, and "yes" there ran the command |
| No connection at all | The hook ended at once, Claude asked |
| "No" in the terminal first | The hub was told; an "allow" sent afterwards was refused |
| Two requests in one message | Asked one after the other, each got its own answer; a used or unknown number was refused |
| The connection stands still, "no" in the terminal, then the "allow" arrives | Refused, nothing ran |
| The helper is killed | Claude went on asking |

## To settle while building

- **A helper left over from a connection the server does not know to be dead.** It must end when it hears no sign of life, and must not take the socket of the one that came after it. The throwaway one would have.
- Two Macs with one server: one of them has the requests, and the other says so.
- An answer sent just as the connection breaks is "uncertain", as on the Mac: the card says to look in Claude.
- A server that asks for a password or a code at each login needs a connection the user has opened already.
- The helper has to be one small file for Linux on both kinds of processor. In what it is written is open.
- A click on such a session cannot bring its terminal tab forward.

# Sessions on other computers over SSH

Status: the helper, the line to it and the reading of what it brings are built and tested without a server. The app does not use them yet: there is no way to name a server, and nothing is put on one.

## What it will do

A Claude Code that runs on a server stands in the same list as those on this Mac, with the name of the server. Its permission requests come to the notch and are answered there. Where the connection is lost, Claude asks in its terminal, as it does without the hub.

The user names a server in the settings; nothing is looked for or connected without that. The hub says what it will put there, and takes it away again when the server is removed.

## How it is built

```
Claude on the server -> hook -> socket in a closed folder -> helper == ssh == hub on the Mac
```

- **The hub starts `ssh` itself** and speaks with the helper over its input and output. So nothing listens on the Mac, the server needs no way to reach it, and no forwarding has to be allowed on the server. Jump hosts, keys and the agent are those of the user's own `~/.ssh/config`; the hub reads no key and never answers a question for a password (`BatchMode`).
- **The helper lives as long as the connection.** It keeps a socket for the hooks in `~/.notch-hub`, which only the user can enter. When the connection ends, or the hub says nothing for 20 s, it ends, and every hook that waits is told nothing.
- **A later helper takes the place of an earlier one**, whether that was left over from a dead connection or belongs to another Mac. It puts its socket where the other's was; the other notices within a second, says so and ends. The hub that hears this stays away until it is turned on again.
- **A hook that is told nothing prints nothing.** Then Claude goes on asking by itself.
- **Each request has a number made on the server for once.** An answer to one that was answered, taken back or never asked is refused, and the hub is told so.
- **For the hub** this is one more `SessionSource`, `RequestSource` and `ReplyChannel`. What a request means is read by the same dialect of Claude, on the Mac.

| Part | Its job |
| --- | --- |
| `helper/` | `notch-remote`, one small program in Rust without any library, for Linux on both kinds of processor. `notch-remote hook` is what Claude starts, `notch-remote bridge 1` what `ssh` starts |
| `RemoteHosts` | Which names are taken for a server, the messages, one connection (`RemoteLink`) and keeping it up (`RemoteServer`). It knows neither `ssh` nor Claude |
| `SSHLine` | Starts `/usr/bin/ssh` and ends it |
| `RemoteClaudeSessions` in `ClaudeAdapter` | The list of sessions, by the rules for the files on this Mac |

The helper is tested by `cargo test` in `helper`, also on a Mac: what stands for `/proc` can be named as a last word on its command line. Where it has been built, `swift test` sends a request the whole way through it, with a shell in the place of `ssh`. For a server it is built by `cargo build --release --target aarch64-unknown-linux-musl`, or `x86_64-unknown-linux-musl`.

### The messages

Length of the rest (4 bytes, the highest first), kind (1 byte), id (16 bytes), payload. At most 1 MiB and 64 KiB; anything else ends the connection. The same bytes stand in the tests of both sides.

| From the helper | | From the hub | |
| --- | --- | --- | --- |
| `H` | hello, with the home folder | `A` | the answer for an id, as it is to be printed |
| `R` | a request: `KEY=value` labels, an empty one, what Claude said | `L` | let that one go |
| `C` | the asker has left | `P` | sign of life, every 5 s |
| `D` | the answer was written whole | | |
| `G` | there is nobody with that id | | |
| `S` | the time there (8 bytes, milliseconds since 1970) and all sessions, when something changed | | |
| `T` | another helper has taken over | | |
| `P` | sign of life, every 5 s | | |

What became of an answer: `D` is "sent", `G` is "gone", and 5 s without either, or the end of the line, is "uncertain".

The helper ends with 3 when it is of another version, with 4 when its folder is open to others.

**The clocks of two computers** differ. The broker compares when a session changed with when a request came, and a row says "3 min": so each time in a list is moved by the difference between the time here, when the list came, and the time there, when it was told. A session that has not changed keeps the time it had.

### The states

Connecting, connected, unreachable, needs setting up, taken over, off. An unreachable server is tried again after 2, 5, 15, 30 and then every 60 s, after 2 s again when the last connection had held for a minute. In the other states nothing is tried until somebody does something.

## Security

- **The server is not trusted.** What it sends is read with the same limits as anything from outside. Its name on the card comes from the settings, never from the server. An answer goes back only by the connection its request came from, and a request gets an id of ours, so a server can deceive only about itself.
- **It cannot flood the hub.** Bytes are read only as they are dealt with. A connection that brings more than 1000 messages or 64 MiB in a minute is ended. Beyond 32 open requests, or 60 in a minute, a request goes back at once and Claude asks by itself.
- **Nothing gets into a command.** What runs on the server is one line written in the program. The name of the server is letters, digits and `._-@`, and stands behind `--`.
- **`ssh` is told** the user's `HOME`, `USER`, `PATH`, `TMPDIR` and where the agent with the keys is, and nothing else of our environment. No forwarding, no local command. It uses a connection the user has open already, and never becomes one that others use: those would end with ours. What it complains of is not read.
- **The folder on the server** has to be a real one, ours, with mode 0700, or neither the hook nor the helper uses it. The socket has 0600.
- Whoever runs as the same user on the server can ask in Claude's name, as on the Mac.
- "Always allow" is not offered there either.

## Performance

One `ssh` for each server, one short process for each request, a sign of life every 5 s each way (21 bytes). On the server the helper looks at the files of the sessions every 2 s and at its socket every second; the list is sent only when it differs from the last. The program has about 0.5 MB.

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

- Setting up a server and taking it back, the settings, and what a card and a row say.
- A server whose shell greets everybody, also where nobody reads it, says something before the helper does and counts as unreachable.
- A server that asks for a password or a code at each login needs a connection the user has opened already.
- A click on such a session cannot bring its terminal tab forward.

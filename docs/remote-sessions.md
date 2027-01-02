# Sessions on other computers over SSH

Status: built. Setting up, answering and taking back are tested with a shell in the place of `ssh` and scripts in the place of Claude Code and Codex; what was tried with the real ones is under "What was proved". The whole way was tried with both on Linux, in a container.

## What it does

Claude Code and Codex that run on a server, with Linux or macOS, stand in the same list as those on this Mac, with the name of the server. Their permission requests come to the notch and are answered there. Where the connection is lost, the agent asks in its terminal, as it does without the hub.

The user names a server in the settings, under Servers, or chooses one of those that have a name in `~/.ssh/config`; nothing is connected without that. Of that file, and those it includes, only the names are taken, without patterns and without places for code (`User git`); it is read when the pane is opened, and never written. "Add Server…" opens one sheet, as "Connect to Server" of the Finder: the name above, those from `ssh` below it, and what is put there: `~/.notch-hub` with the helper and the files of its plugins, and the plugin `notch-hub-remote` in Claude Code and in Codex, whichever is there. Each server has a line that says how it stands, a switch, and a menu to set it up again or to remove it. Three states have a button that goes on: "Set Up Again", where the helper is missing or speaks another version, "Update Helper", where it works but was put there by an earlier Notch Hub, and "Connect Here", where another Notch Hub has connected. A server that is not reached says why, as far as `ssh` tells: no such name, no answer, not known to `ssh` yet, not the one that was known, or no way in for this user. One that was reached and whose `~/.notch-hub` cannot be used says that.

**Codex has to be told to trust the hook.** At its next start on the server it asks, as on this Mac; until the user has said yes there, its sessions are listed and its requests stay in the terminal. The sheet says so, and nobody says yes for them.

Where only one of the two takes the plugin in, that one works, and the line of the server names the other: "Connected. Codex did not take the change there.", with "Set Up Again". The hub remembers that until it is started anew.

The line of a server that is not reached says what the person can do: whether the name is right and this Mac online, that a Mac needs Remote Login, that a key with a passphrase needs `ssh-add`. `ssh` has the same words for a wrong name and for no network or VPN, so the line names both.

Removing takes all of it away and then the server from the list. Where that fails, as with a server that is gone, the user is told what stays there and chooses: off the list all the same, or keep it. The hub remembers of each server whether something of ours may be on it (`Server.mayHoldOurs`). Where setting up ended before anything could be put there, because it was not reached, has another system or processor, or no agent, "Remove" takes it off the list at once and asks nobody. Whatever is uncertain counts as being there: a connection that broke later, one that was cancelled, a server that was signed in to since, and all that were saved by 0.5.1 or earlier.

- A row says "shop · dev-vm", or "shop · Claude on dev-vm" where the list has several agents; a card says "Claude on dev-vm asks to use Bash". A name of more than 24 letters is cut in the middle there.
- Such a session cannot be opened from here, so its row is no button and its card offers nothing to open.
- "Answer Requests from the Notch" and the switch of Sessions count for servers too. With Sessions off, nothing is connected or set up, the line says "Off, as Sessions is.", and the menu can still remove a server.
- A card of Codex stands 20 s, and for Codex on a server counts what counts for it here: what can be answered and what is a notice only. While it waits the list says so, from helper 7 on also in the terminal ([integrations.md](integrations.md)). From helper 8 on there is none for what Codex reviews itself, and a turn of Codex that an error has ended is "Stopped", as on this Mac.
- A turn of Claude that was broken off is not "Done", from helper 9 on and in sessions begun after "Update Helper": [connect.md](connect.md#a-turn-that-was-broken-off).
- Claude's questions and plans come from a server too: [questions.md](questions.md). An earlier helper passes them on as well, but its hook waits only 70 s: such a card stands 60 s, and with "Update Helper" ten minutes, in sessions begun afterwards.
- Servers do not need the plugin on this Mac.

Not in this version: requests of further logins (`CLAUDE_CONFIG_DIR`, `CODEX_HOME`), bringing the terminal tab forward, servers that ask for a password.

## How it is built

```
Claude or Codex on the server -> hook -> socket in a closed folder -> helper == ssh == hub on the Mac
```

- **The hub starts `ssh` itself** and speaks with the helper over its input and output. So nothing listens on the Mac, the server needs no way to reach it, and no forwarding has to be allowed on the server. Jump hosts, keys and the agent are those of the user's own `~/.ssh/config`; the hub reads no key and never answers a question for a password (`BatchMode`).
- **The helper lives as long as the connection.** It keeps a socket for the hooks in `~/.notch-hub`, which only the user can enter. When the connection ends, or the hub says nothing for 20 s, it ends, and every hook that waits is told nothing. The hub leaves a line that is silent for as long. Every byte counts as a sign there, not only a whole message: a long request takes its time on a slow connection.
- **A later helper takes the place of an earlier one**, whether that was left over from a dead connection or belongs to another Mac. It puts its socket where the other's was; the other notices within a second, says so and ends. The hub that hears this stays away until it is turned on again.
- **A hook that is told nothing prints nothing.** Then the agent asks by itself.
- **Codex is never asked anything.** A client of its service would give the user's sessions its own name ([integrations.md](integrations.md)). Only its files are read, and only its own commands change its settings.
- **Each request has a number made on the server for once.** An answer to one that was answered, taken back or never asked is refused, and the hub is told so.
- **For the hub** this is one more `SessionSource` for each agent, a `RequestSource` and a `ReplyChannel`. What a request means is read by the same dialects as here, on the Mac. A source is an agent on a computer, so a list of one says nothing of the other. Codex's sessions go past the broker, as on this Mac.

| Part | Its job |
| --- | --- |
| `helper/` | `notch-remote`, one small program in Rust without any library, for Linux and macOS on both kinds of processor. What each system tells of processes is asked in a file of its own under `src/process`. `notch-remote hook` is what Claude starts, `hook --stopped` and `hook --mode` what it starts only to tell something, `hook codex` what Codex starts, and `bridge` with the version of the messages what `ssh` does |
| `RemoteHosts` | Which names are taken for a server, the messages, one connection (`RemoteLink`) and keeping it up (`RemoteServer`). It does not know `ssh`, and of the agents only the labels their hooks may send |
| `SSHLine` | Starts `/usr/bin/ssh` and ends it |
| `RemoteClaudeSessions` in `ClaudeAdapter`, `RemoteCodexSessions` in `CodexAdapter` | The lists of sessions, by the rules for this Mac. Those for Codex are in `HeldRollouts`, for both places |
| `ServerInstaller` in `ServerSetup` | Sets a server up and takes that back, for whichever agents it is given. `ServerScripts` has what is run there, `ServerWords` reads what that says |
| `ServerAgent.claude` in `ClaudeLink`, `.codex` in `CodexLink` | The commands by which each takes the plugin in and gives it up |
| `ServerStore`, `ServerConnections`, `Servers` in `App` | The list the user has made, one connection for each server that is wanted, and what is connected with what |

The helper is tested by `cargo test` in `helper`, also on a Mac: what stands for `/proc` can be named as a last word on its command line. Where it has been built, `swift test` sends a request the whole way through it, with a shell in the place of `ssh`. `build-app.sh` builds it for Linux twice and once for every Mac from macOS 13, and puts it on the shelf under `remote/`. Without Rust it is left out, and the app then has no Servers.

### The sessions of Codex

Which there are is known by the files that a running `codex` of this user holds open, as on this Mac: by `/proc/<pid>/fd` on Linux, by `libproc` on macOS. A rollout may have hundreds of megabytes and holds the conversation, so it stays where it is. The helper reads on from where it was, looks at the first 256 bytes of each line, and tells of each session its id, folder and title, who has started it, whether it works and since when, why an error has ended its last turn, and which process holds it. The session in which Codex reviews requests itself is left out, from helper 8 on. Of the processes it tells whether they have a terminal, whether they serve on their own and when they began. What follows from that is decided on the Mac.

Where the system does not let the helper see what a `codex` holds, it says that something cannot be read, and the list has its quiet line for that. A program can close itself to others of the same user (`PR_SET_DUMPABLE` on Linux), and then this is what happens. By its source Codex 0.180 does that only in its sandbox, its proxy and its voice, not in the program that holds the sessions.

It looks every 2 s, on a thread of its own, so that a long rollout holds up nothing of Claude.

**A turn that an error has ended** (from helper 8 on) has one word of ours in the list: `tooManyRequests`, `signIn`, `billing` or `other`. The helper finds it as the hub does here ([integrations.md](integrations.md#a-turn-of-codex-that-an-error-has-ended)), in the last 512 bytes of the line that ends the turn. It stands there until the next turn, so the hub tells of it only when the turn has ended since the last list of this connection, by the clock there (`EndsBetweenLists`). Whether it was seen at work does not count: a limit ends a turn within a tenth of a second, and the helper looks every 2 s. A turn that has ended while nobody was connected is "Done", when it was seen at work before.

**What Codex reviews itself** (from helper 8 on) is not asked of the hub. `notch-remote hook codex` looks into the record of the session before it says a word to the helper, by the same rule as on this Mac ([integrations.md](integrations.md#answering-codex), `review.rs` and `TurnReviewer`), and then ends at once: nothing printed, and 0, as where no hub is connected. With any doubt it asks.

**Nobody has to trust the hook anew for that.** Codex 0.180 keeps two digests of a hook that its user has trusted: of what `hooks.json` says of it, and of all files in the folder of the plugin (its source, `plugin_fingerprint.rs` and `plugin_trust.rs`). `~/.notch-hub/notch-remote` is not in that folder, so another helper in its place changes neither.

### Setting up

Two connections, each with one command that is made of constants of the program. What differs goes over the input. A command is `exec sh -c '…'`, so that a login shell of any kind only has to pass it on, and the script has none of the signs that some shell reads within such quotes.

1. **Look:** `uname -sm`, and whether there is a `claude` or a `codex`. Often only the shell somebody types in knows where, so the script asks that one for its `PATH` (10 s, by `timeout`, or by Perl where that is missing, as on a Mac before macOS 27), and adds the places that installers use. Nothing is changed. Without either agent it ends here.
2. **Set up:** the size of the helper and the helper itself come over the input, to a file beside the old one. It has to be whole. It lays out its plugins (`notch-remote catalogue`), in `claude` and `codex`. Claude takes its own in by `plugin marketplace add`, `plugin install` and `plugin update`, Codex by `plugin marketplace add` and `plugin add`, and each one's `plugin list` has to name it. Only then does the new helper take the old one's place.

An agent that fails is left as it was before, and the other goes on. When none is left, all is taken back where nothing of ours was there before; where there was, it stays and goes on working. One that cannot even say what plugins it has, such as a Codex from before there were any, is not tried. The script does not stop when the connection breaks: half of it would be worse. An agent gets 40 s for each command, a connection 240 s and 1 MiB. The first look gets 60 s, and a second try where nothing came back.

`codex plugin list` is always given the name of our catalogue: for all of them it asks its server, and may wait for minutes.

**Removing** asks each agent to give the plugin up, and goes on only when its list no longer has it: a plugin without its files would be an error in every session. Where one keeps it, all the files stay, and the other takes the plugin in again. A Codex that cannot list its plugins counts as one that keeps it only if its `config.toml` names ours. Then the files are removed by their names, and each folder if it is empty. Without an agent only the files go; the hook of a plugin that is left does nothing without the helper.

What a script says stands in lines that begin with `notch-hub:`. Greetings and errors around them are not read, and none of the server's words are shown: each failure has a sentence of ours.

How long a card stands, the hook waits and the agent waits for its hook is told [in one table](questions.md#how-long-a-card-stands) for this Mac and for servers.

An older helper that stays, because no agent took the newer plugin in, lays out its own plugins again: it would not know what the newer line says to it. Between the two, for some seconds, the hook of a session that begins just then is silent, and the agent asks.

Whoever changes a `hooks.json` in `helper/plugin` raises the version in the `plugin.json` beside it, or the agent keeps its old copy. Codex then asks anew whether to trust the hook.

### The first words

The command that starts the helper prints a line before it, `notch-hub:helper=<number>`. All before that line is a greeting of the server's shell and is passed over, up to 64 KiB. The number is what `notch-remote version` tells; the helper of 0.4.0 knows no such word and counts as 0. Whoever changes what the helper does raises `NUMBER` in `helper/src/main.rs` and `HelperStart.newest` in the hub, and the hub then offers "Update Helper". A helper with a higher number, put there by a newer hub on another Mac, is left as it is.

The number also tells which messages to speak: from 5 on `bridge 4`, from 4 on `bridge 3`, from 3 on `bridge 2`, before that `bridge 1`. So the helpers of 0.4.0 to 0.4.2 go on working for Claude, and are told as earlier ones; Codex comes with "Update Helper". In version 4 a request says of the files it names where they lead (Security), and in version 3 it may say how long its hook waits; an earlier hub would refuse one with a label it does not know, so to that the helper leaves it out. It also brings `E`, which an earlier hub would hang up on, so that one is not told. The other way round, the helper of today speaks to an earlier hub as those did.

### The messages

Length of the rest (4 bytes, the highest first), kind (1 byte), id (16 bytes), payload. At most 1 MiB and 64 KiB; anything else ends the connection. The same bytes stand in the tests of both sides.

| From the helper | | From the hub | |
| --- | --- | --- | --- |
| `H` | hello, with the home folder | `A` | the answer for an id, as it is to be printed |
| `R` | a request: `KEY=value` labels, from version 3 on `NOTCH_PATIENCE` among them and from 4 on `NOTCH_LINKS`, an empty one, what the agent said | `L` | let that one go |
| `C` | the asker has left | `P` | sign of life, every 5 s |
| `D` | the answer was written whole | | |
| `G` | there is nobody with that id | | |
| `S` | the time there (8 bytes, milliseconds since 1970) and all sessions, when something changed | | |
| `X` | from version 2 on: the time there, and all sessions of Codex with its processes, when something changed | | |
| `E` | from version 3 on: what a hook of Claude only tells, with its session and one word as JSON: a turn was stopped, from helper 6 on how a session works, or from helper 9 on that a turn was broken off, by the user or not, 1 KiB at most; the id is all zeros | | |
| `T` | another helper has taken over | | |
| `P` | sign of life, every 5 s | | |

In `X` stand, after the time, the number of processes (2 bytes), each with its id (4), whether it has a terminal (1) and serves on its own (2) in one byte, and its start (8, as the time, 0 when it is not known); then each session with the id of its process (4), whether it works (1), and a length (4) with a few fields as JSON, each as Codex wrote it: `id`, `cwd`, `source`, `since`, `title`, and from helper 7 on `result`, when something that was to be done was last over or refused, `command`, a number: when the latest command of that process began that still runs, in milliseconds since 1970, and 0 for none, and from helper 8 on `stopped`, one word of ours, where an error has ended the last turn. By these the hub sees that a question was answered in the terminal ([integrations.md](integrations.md#answering-codex)). A command is a child that leads a process group of its own; our own hook is none. Linux tells its start only from the second in which the computer was started, so the hub allows for one second. An earlier hub passes these three fields over, and from an earlier helper they are missing: no other messages were needed. Nothing stands there for a file that could not be made out. A request of Codex has the label `NOTCH_AGENT=codex`, which the command line of the hook says and no variable can; no other name is taken.

An answer is written at once or not at all; only where a pipe (64 KiB) has no room for the end of a long one, `ssh` gets 250 ms to take the rest.

What became of an answer: `D` is "sent", `G` is "gone", and 5 s without either, or the end of the line, is "uncertain".

The helper ends with 3 when it is of another version, with 4 when its folder is open to others.

**The clocks of two computers** differ. The broker compares when a session changed with when a request came, and a row says "3 min": so each time in a list is moved by the difference between the time here, when the list came, and the time there, when it was told. A session that has not changed keeps the time it had.

The way of the message is in that difference too. Whether something followed a question of Codex is asked by the smallest difference of the connection: only that ends the waiting for good. Where it follows by the difference of this list alone, the list was long on its way or the clock there was set back, and nobody can tell which: the session says "Working" for as long as that is so, and waits again with the next list that shows otherwise. After the clock was set back, a turn that began before says "Working" to its end.

**What is not shown is not told.** A list of Codex comes with each command there. One that changes nothing in what is shown goes no further than `RemoteCodexSessions`, and of several that wait to be read only the last counts.

### Connections the user has open

With `ControlPath` in the user's settings our `ssh` goes through a connection they have opened. If that one is dead, as after the Mac has slept, `ssh` waits for it without end: neither `ConnectTimeout` nor `ServerAliveInterval` counts there. So after a line that was silent too long the next one to that server is one of its own (`ControlPath=none`), and it stays so until the app ends, or until that is refused: whoever has to type a password gets in only by the connection they have opened. `SSHProgram` remembers it, for setting up as well.

Settings the user has for a tunnel (`SessionType`, `StdinNull`, `ForkAfterAuthentication`) are overruled for ours: with them nothing would run there, or it would hear nothing from the hub. An `ssh` that does not end when told to is killed after two seconds, or a server could not even be turned off.

### What ended unheard

While a connection is lost the sessions of that server are not in the list. Those that worked are remembered (`SessionTracker`): one that is back and rests, in the same process, has ended its turn meanwhile, and is told as finished.

### The states

Connecting, connected, connected to an earlier helper, unreachable, needs setting up, taken over, off. An unreachable server is tried again after 2, 5, 15, 30 and then every 60 s, after 2 s again when the last connection had held for a minute. When this Mac wakes, or is in another network (`NetworkNews`, `Nudge`), the wait is cut short and begins anew, but no try comes sooner than after 2 s. In the other states nothing is tried until somebody does something.

## Security

- **The server is not trusted.** What it sends is read with the same limits as anything from outside. Its name on the card comes from the settings, never from the server. An answer goes back only by the connection its request came from, and a request gets an id of ours, so a server can deceive only about itself.
- **It cannot flood the hub.** Bytes are read only as they are dealt with. A connection that brings more than 1000 messages or 64 MiB in a minute is ended, also when they come as complaints of `ssh`. Beyond 32 open requests, or 60 in a minute, a request goes back at once and the agent asks by itself. Its requests wait behind those of this Mac, and each server has its turn (`RequestCard.place`); only the one in front is never replaced. The marks of finished turns, the modes of Claude and the questions of Codex are kept for each computer by itself, and the marks written once for a list. A time still to come counts as none (`Date(told:)`).
- **A path that leads elsewhere says so,** as on this Mac: a repository there may hold a link, `NOTES.md` to `~/.bashrc`. The hook follows the paths a request names (`links.rs`) and sends them along as they were given, each with the places it leads to. The hub shows that of the paths it has read itself, and says so where the hook has none for it. It helps against a repository, not against the server: that could say anything. Of a helper before the fifth nothing is known, and nothing is said.
- **Nothing gets into a command.** What runs on the server is one line written in the program. The name of the server is letters, digits and `._-@`, and stands behind `--`.
- **`ssh` is told** the user's `HOME`, `USER`, `PATH`, `TMPDIR` and where the agent with the keys is, and nothing else of our environment. No forwarding, of keys and tickets neither, no local command, and nothing is written to the list of known servers. It uses a connection the user has open already, and never becomes one that others use: those would end with ours. Of what it complains of the last 4 KiB are looked at once it has given up, to choose one of our own sentences (`Obstacle`); the words themselves are neither shown nor kept.
- **A server in the local network** needs the consent that macOS asks for at the first try. `ssh` counts as a part of the app there, so the same name may work in a terminal and not here. Until the user has said yes the try fails with "No route to host", as with a server that is off; the line of the server names both. After the yes "Set Up Again" goes on. On 2026-12-29 a first try failed in this way while the server answered in a terminal; the very words of `ssh` were not kept, "No route to host" is what is expected of it.
- **The folder on the server** has to be a real one, ours, with mode 0700, or neither the hook nor the helper uses it. The socket has 0600.
- **What was said when a turn was stopped or broken off stays on the server:** the hook leaves only the session and [one word](connect.md#a-turn-that-was-stopped). Whose session it was is told by the connection, so a server can say that of its own alone.
- **What was said to Codex stays on the server.** Of a rollout only the fields named above go to the Mac. Of an error neither its words nor those of Codex for its kind do, only one of four words of ours.
- **The hook of Codex opens one file by a path it is given,** to see who reviews the turn: an ordinary one of this user, no link, whose name ends in `.jsonl`. Nothing of it goes out, and whatever stands in it allows or denies nothing: a forged one only keeps its own request from the notch.
- Whoever runs as the same user on the server can ask in the name of an agent, as on the Mac.
- "Always allow" is not offered there either.
- **Nothing is put anywhere without a click** on "Set Up" below the words that say what. The settings of an agent are changed by its own commands alone, and to trust the hook is left to the user.
- **Removing goes by names of ours**, never by a pattern a stranger's file could meet, and not through a folder that is a link or belongs to somebody else.
- The helper is as trustworthy as the app it came in: it is not signed for the server. The one for Macs has a signature without a name, since Apple's processors start nothing without one.
- **`unsafe` code** stands only in `src/process/mac.rs`: four calls of macOS that Rust cannot check, for the start and the arguments of a process, which there are, and what files they hold open. Of the arguments only the word is told whether Claude was started to print one answer, of the files only the rollouts of Codex are looked at.

## Performance

One `ssh` for each server, one short process for each request, for each word to Claude and for each end of a turn, a sign of life every 5 s each way (21 bytes). On the server the helper looks at the files of the sessions every 2 s, those of Claude four times a second while somebody waits for an answer, and at its socket every second; a list is sent only when it differs from the last. For Codex it goes through the names of all processes, and of a rollout reads only what is new; the first time it reads the whole of each that is open, in pieces of 256 KB: 200 MB in 0.02 to 0.05 s of the processor. Each request of Codex takes the hook 2 ms, and 12 ms where it has to look through 16 MB. The program has about 0.5 MB, that for Macs 0.8, and goes over once. Without a server nothing of this runs. Not even `ssh` is started. A server that is off, or taken over, costs nothing either.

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

The same day all of it again with the helper and the code of the app as they are, through setting up and removing:

| Case | What happened |
| --- | --- |
| Setting up, again over itself, removing, removing twice | 1.5 s; each ended well; Claude's own copy of the plugin stays in its cache, as after any `claude plugin uninstall` |
| "Yes" in the terminal first | Claude leaves the hook waiting; the card turned into "Check in Claude" within the second, the hook was let go, a late "deny" was refused |
| The helper is killed | The card went, Claude asked, the hub was connected again after 2 s |
| Nothing is said to the helper for 20 s | It ended, Claude asked |
| A second hub connects | The first was told, the second answered |
| The server is turned off | Its card and its sessions went, nothing went on running there |
| No Claude, a Claude that refuses, a link in the place of `~/.notch-hub` | Each said so, nothing was left there |
| A `.bashrc` that never ends for whoever types | Set up after 10 s |
| The user's own `ControlMaster auto` | Ending ours would have ended the user's session as well; with `ControlMaster=no` it does not |

The Linux program for x86_64 was started there and said hello; it has not carried a request.

The same day on another Mac, with an Intel processor, macOS 15.8 and Claude Code 2.1.232, over the network, with the code of the app and a stand-in for the model:

| Case | What happened |
| --- | --- |
| Setting up, again over itself, removing, removing twice | 5 s; each ended well |
| Allow, deny, "yes" in the terminal first and a late "deny" | As on Linux |
| The helper is killed; the server is turned off | As on Linux |
| A `.zshrc` that never ends, without `timeout` there | Set up after 24 s; no shell was left |
| The usual home of the user | Set up, connected, told of the sessions, removed. Claude keeps its copy of the plugin in its cache and an empty entry in its settings |

Later that day on the same Mac, behind a shell that greets: the helper of 0.4.0 was told as an earlier one, was replaced, and the new one connected. A name nobody has, a computer where nobody listens and a server that refuses the user were each told as what they are.

A Mac with a processor of Apple's has only run the tests of the helper, not been a server.

Codex, on 2026-12-29 with 0.180.0 on this Mac, in a home folder of its own and with a shell in the place of `ssh`: its own commands took the plugin in, twice, and gave it up again, and nothing of ours was left in its settings. With stand-ins for the processes and for Codex, a session was listed, and an answer from the notch reached the hook.

On Debian 12 (arm64) in a container, with the published Codex 0.180.0 and a small program in the place of the model, through the real `ssh`: both agents took their plugins in within 2 s; Codex asked whether to trust the hook; its session was listed with its title, as working and at rest; "Allow" ran the command, "Deny" did not, and after "Leave to Codex" as well as with the hub gone Codex asked by itself. Claude Code 2.1.358 beside it asked and was answered in its own name. Taking away left nothing but Codex's note that the hook had been trusted, so it does not ask again when the same one comes back. On an Intel Mac with macOS 15.8 the same was tried with Claude Code and a stand-in for Codex.

2026-12-30, through the real `ssh` to a container with Debian, with the code of the app and the helper of 0.8.2:

| Case | What happened |
| --- | --- |
| The user's own shared connection stands still | Left after 20 s of silence, connected by one of its own 2 s later. Before, each try hung at the same dead connection |
| `StdinNull yes`, `SessionType none`, `LogLevel QUIET` for that server | Connected and stayed. Before, `StdinNull` ended it at once, again and again |
| A request of 800 KB at 25 KB a second | Arrived after 34 s, the connection held |
| A plan of 64 KB, approved | The whole answer reached the hook, also on the slow connection |
| The server stands still for 45 s | Told after 20 s, connected again within 3 s after it was back; no helper was left there |

2027-01-02, helper 8 and Codex 0.180.0 on this Mac, in a home folder of its own, with the plugin's own `hooks.json`, a small program in the place of the model and another in the place of the hub; `/proc` was laid out by hand:

| Case | What happened |
| --- | --- |
| Codex reviews itself | The hub was asked nothing, Codex asked its reviewer at once, the command ran. Of the two sessions that were open one was told |
| The user reviews | The hub was asked, and its "allow" ran the command |
| The model answers 429, 401 | Told as `tooManyRequests` and `signIn`. The first was over before the helper had seen it at work |

The helper for Linux, in a container with Debian, said the same of the files that Codex had written in 24 earlier trials, and its tests passed there.

The same day, helper 9 and Claude Code 2.1.358 on this Mac, with the plugin as the helper lays it out, a stand-in for the model and a small program in the place of the hub: a stop was told as broken off by the user, a good turn with its mode alone, a 401 as `authentication_failed`. On Linux this was not tried.

**Not tried with Codex:** helper 8 beside a Codex that runs on Linux, its background service on a server (it ran with `--no-daemon`, which one that was only unpacked asks for), a real Codex on a Mac server, and a server with x86_64.

## Known gaps

- A session of an app on a server, not of a terminal, is "Done" while a command of Claude still runs there: [architecture.md](architecture.md#how-sessions-are-read).
- A server that asks for a password or a code at each login needs a connection the user has opened already.
- Where the shell on the server exports `CLAUDE_CONFIG_DIR` or `CODEX_HOME`, the plugin still goes to the usual login.
- An agent that is installed on a server later gets the plugin by "Set Up Again" in the menu of the server; the hub does not notice it by itself.
- A program of Codex that is not called `codex`, as one that was unpacked and never renamed, is not found.
- A setting up that was cancelled may go on there to its end. "Set Up Again" and "Remove" work after it.
- csh gives 1 and not 127 for a program that is not there; the helper is started by `sh` for that reason too.
- A Mac that has a Notch Hub of its own and is a server of another asks in both. Which of the two answers Claude takes has not been tried.
- Two Macs that remove and set up at the same time are not kept apart.

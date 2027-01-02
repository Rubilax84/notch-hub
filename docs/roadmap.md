# Notch Hub: roadmap

In the order of development. Work after version 1 is a proposal: its order can change, since the parts hardly depend on each other.

## Next (proposed on 2027-01-02)

After a look at similar apps and at what the agents offer today. Each step is a version of its own, and is worth something without the next. What others are blamed for most is memory, processor and breaking with each update of an agent, so the first step adds nothing new.

| Step | What | Why now | First to find out |
| --- | --- | --- | --- |
| A. It keeps working | Codex reviews requests by itself in many sessions since 0.180: no card for what it settles alone, here and on servers (built). Stopped by an error, told of Codex too: it stands in its own file (built) | Agents changed under what is built | Found on 2027-01-02: Codex's new way of keeping threads breaks nothing; plans in Claude's sidebar cannot be told of ([questions.md](questions.md#known-gaps)) |
| B. An honest state | Claude: a turn that was broken off is not "Done", here and on servers (built). What still runs after a turn, and waits that no card tells of, needed nothing: the files of the sessions tell both | "Done" that is not done is the worst thing a hub can say | Found on 2027-01-02 with 2.1.358. It needs one "Update Claude Connection" of the user, and "Update Helper" on servers. Left: a command that still runs in a session of an app on a server ([remote-sessions.md](remote-sessions.md#known-gaps)) |
| C. Every terminal | A click finds the session inside `tmux`, in WezTerm and in Kitty | Asked for most often elsewhere; here such a session is no button | A pane that is shown in one window only, and nothing in doubt |
| D. A fourth agent | OpenCode: its sessions, and its requests answered by a click, each by its own id | The only other widely used one that lets an onlooker answer a single request | Its second version has another interface than the first; how stable it is |
| E. Commands and sounds | A build or a test run is over or has failed (22). A short sound in place of the voice, by the same rules of quiet | Results of commands belong beside those of agents | Whether people remember to put a word before a command |

Kept for later: how full the context of a session is and its model (Claude's mods, a young interface), questions of MCP servers answered by a click, limits of Claude on servers, an Apple certificate with an entry in Homebrew, Siri (30).

Not planned, and why: answering Antigravity, Gemini, Copilot, Droid or Amp (their hooks run before every step and do not know whether anybody would be asked); writing to an agent from the phone (the agents' own apps do it); hotkeys, rules or voice that approve (a person presses the button); a history of costs (others have it, and it is often wrong).

## Done

1. The notch on the MacBook and a glass capsule on external displays.
2. A live list of Claude Code sessions from all config folders.
3. A click on a session [opens it](open-session.md) in the Claude app, or its tab in iTerm, Terminal, Ghostty or Warp.

## Version 1: answering from the notch (built)

4. The answering engine: a request reaches the app, the answer goes back.
5. The request card: the whole command, Allow, Deny, Leave to Claude. [Claude's questions and plans](questions.md) have cards of their own (built).
6. A queue and several displays: the card opens where the pointer is, and requests never replace each other.
7. [The built-in Claude integration](integrations.md) works whether Claude is there or not, and notices it coming and going.
8. [The frame of modules](modules.md): the hub knows a module only by its interface. Sessions are the first one.
9. [Every MacBook](displays.md): all notch sizes and scales, the Dynamic Island, Macs without either.
10. Testing by an agent that did not write the code, and fixes.
11. Pre-final version for the owner to try.

## Version 1.1: everyday use

12. [Limits of the agents](limits.md) (built): how much of its allowance each agent has used and when it starts anew. Claude, Codex and Antigravity, every profile.
13. [Mac load](mac-load.md) (built): power, processor, temperature, memory, and which job is choking the machine. [Keep Mac Awake](keep-awake.md) (built): while agents work, or always.
14. [Open at login](open-at-login.md) (built): a switch in the settings, off until the user turns it on.
15. [The layer for outside programs](clients.md) (built): a program knows the hub, connects by itself and decides what to show and how. Some of the later items become its clients.
16. [Built-in integrations](integrations.md): sessions of Codex and Antigravity in the same list, and answers to Codex (built).
17. [envai](envai.md): its quarantine, why each thing is there, putting it back by a click, and trusting a file that stopped a start (built). envai asks the hub when it is there and the terminal when it is not.
18. [Settings](settings.md) (built): plugins on and off, answering on and off, background sessions, when external displays get the capsule.
19. A fallback for reading sessions, in case Claude changes its file format. `claude agents --json --all` would do: no login, no network, nothing left behind. It knows less than the files (no times, no command that still runs) and has to be asked again and again, so only once the files fail.

## Version 1.2: tools for developers

20. [Code](code-hosts.md) (built): pull requests, merge requests and builds from GitHub and GitLab.
21. [Sessions on other computers over SSH](remote-sessions.md) (built): what Claude Code and Codex do on a Linux server or another Mac in the same list, and its requests answered from the notch. Servers are added in the settings, which put a helper there and take it away again. Later: further logins, opening the terminal tab. Also later, as an option that is off at first: [the limits](limits.md) of Claude on a server, for whoever has Claude only there. Each request names the computer it comes from, and no other computer can pass for this Mac.
22. Long commands: a build or a test run in the terminal is over, or has failed. A client of the layer for outside programs.
23. Local servers: what listens on which port, for which project, and stopping it.
24. Containers: what runs, what fell over.

## Later: a hub

25. A file shelf with previews of `.3mf` and `.stl`.
26. Print farm: print progress and new orders.
27. Quick input: a task for an agent or a note, by a hotkey.
28. Everyday modules: music and timer, the next meeting, mail. Each after a check of what macOS lets an app read.
31. [The hub says aloud what happens](voice.md) (built), in a natural woman's voice, in English, off until it is turned on: who waits and with what, what has ended or failed and why, which app loads the Mac, which limit is near. Later, if wanted: another language, which needs another voice.
30. Siri and voice. First a trial of one action, "Who is waiting for me?", as an App Intent: it needs no microphone of the hub's own, and the action then stands in Spotlight and Shortcuts too.
    - To find out: whether macOS takes the description of the actions from an app that is built without an Xcode project and is not notarized, and whether Siri understands the name of the app within a Russian sentence (a second name may help).
    - Then: limits, opening a session by its name, keeping the Mac awake, clearing what is done. Names of sessions are spoken aloud, so that has a switch.
    - Later, if wanted, a voice of the hub's own on the same actions: it listens only while a key is held, and Apple's dictation on the Mac knows Russian and Ukrainian.
    - **Never by voice:** allowing a request or approving a plan. Anyone in the room can say it, and words are misheard. Voice may open the card; a person presses the button.

## If it is given to others

29. An icon, a disk image and [updates](updates.md) (built, the first version is 0.2.0). An Apple certificate, a Russian interface.
32. A way to say thanks with money: one quiet line "Support Notch Hub" in the settings beside the version, at the foot of the page and in the README. Never a window or a reminder. Needs an address first.

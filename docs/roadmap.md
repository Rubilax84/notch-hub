# Notch Hub: roadmap

In the order of development. Work after version 1 is a proposal: its order can change, since the parts hardly depend on each other.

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
19. A fallback for reading sessions, in case Claude changes its file format.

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
31. **Next: the hub says aloud what happens**, in a natural woman's voice (Kokoro, `af_heart`, English), off until it is turned on. It says who, and what of: what an agent wants to do, what it asks, what has ended or failed and why, which app loads the Mac, which limit is near.
    - Names make each sentence new, so it is spoken on the Mac as it comes, and nothing leaves it. To find out: a smaller form of the model, its place on the disk (fetched only by whoever turns it on), the time to the first word, memory, and how names of projects and commands sound.
    - Commands and secrets are never read out word for word: a sentence of our own says what kind of thing is asked. A switch leaves names out.
    - A switch for each kind (waits, done, failed, load, limits), once for each event, several at once in one sentence, silent on a locked screen and during a call.
30. Siri and voice. First a trial of one action, "Who is waiting for me?", as an App Intent: it needs no microphone of the hub's own, and the action then stands in Spotlight and Shortcuts too.
    - To find out: whether macOS takes the description of the actions from an app that is built without an Xcode project and is not notarized, and whether Siri understands the name of the app within a Russian sentence (a second name may help).
    - Then: limits, opening a session by its name, keeping the Mac awake, clearing what is done. Names of sessions are spoken aloud, so that has a switch.
    - Later, if wanted, a voice of the hub's own on the same actions: it listens only while a key is held, and Apple's dictation on the Mac knows Russian and Ukrainian.
    - **Never by voice:** allowing a request or approving a plan. Anyone in the room can say it, and words are misheard. Voice may open the card; a person presses the button.

## If it is given to others

29. An icon, a disk image and [updates](updates.md) (built, the first version is 0.2.0). An Apple certificate, a Russian interface.

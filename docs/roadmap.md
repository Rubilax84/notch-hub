# Notch Hub: roadmap

In the order of development. Work after version 1 is a proposal: its order can change, since the parts hardly depend on each other.

## Done

1. The notch on the MacBook and a glass capsule on external displays.
2. A live list of Claude Code sessions from all config folders.
3. A click on a session opens it in the Claude app.

## Version 1: answering from the notch (built)

4. The answering engine: a request reaches the app, the answer goes back.
5. The request card: the whole command, Allow, Deny, Leave to Claude.
6. A queue and several displays: the card opens where the pointer is, and requests never replace each other.
7. [The built-in Claude integration](integrations.md) works whether Claude is there or not, and notices it coming and going.
8. [The frame of modules](modules.md): the hub knows a module only by its interface. Sessions are the first one.
9. [Every MacBook](displays.md): all notch sizes and scales, the Dynamic Island, Macs without either.
10. Testing by an agent that did not write the code, and fixes.
11. Pre-final version for the owner to try.

## Version 1.1: everyday use

12. [Limits of the agents](limits.md) (built): how much of its allowance each agent has used and when it starts anew. Claude, Codex and Antigravity, every profile.
13. [Mac load](mac-load.md) (built): power, processor, temperature, memory, and which job is choking the machine.
14. [Open at login](open-at-login.md) (built): a switch in the settings, off until the user turns it on.
15. [The layer for outside programs](clients.md): a program knows the hub, connects by itself and decides what to show and how. Some of the later items become its clients.
16. [Built-in integrations](integrations.md): sessions of Codex and Antigravity in the same list (built); answers to Codex, and with them its "waiting" (next).
17. envai as a built-in plugin (next after the sessions of Codex and Antigravity): what envai moved to its quarantine or stopped a start for, with the reason, and from the notch putting it back, trusting it or deleting it. envai sends its notices and questions to the hub when it is there, as Claude does with its requests, and to the terminal and macOS when it is not. It takes an answer only from the hub it knows by its signature, since an agent can run any command too.
18. [Settings](settings.md) (built): plugins on and off, answering on and off, background sessions, when external displays get the capsule.
19. A fallback for reading sessions, in case Claude changes its file format.

## Version 1.2: tools for developers

20. [Code](code-hosts.md) (built): pull requests, merge requests and builds from GitHub and GitLab.
21. Long commands: a build or a test run in the terminal is over, or has failed. A client of the layer for outside programs.
22. Local servers: what listens on which port, for which project, and stopping it.
23. Containers: what runs, what fell over.

## Later: a hub

24. A file shelf with previews of `.3mf` and `.stl`.
25. Print farm: print progress and new orders from LayerFlow3D.
26. Quick input: a task for an agent or a note, by a hotkey.
27. Everyday modules: music and timer, the next meeting, mail. Each after a check of what macOS lets an app read.

## If it is given to others

28. An Apple certificate, an installer, updates, a Russian interface.

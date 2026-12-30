# Opening a session

## What it does

A click on a session leads to where it runs: a click on its row or tile, on its words in the closed notch, or on "Open Session" of a card that only tells something. All go the same way.

| The session runs in | What comes |
| --- | --- |
| The Claude app | That very session, by the link of the app |
| iTerm | Its window, with its tab and its split chosen. A minimised window comes back, and macOS changes to the Space or the full screen it is on |
| Another terminal or an editor | The app, in the window it had last |
| The background of another session, as when Claude has started Antigravity | That other session, in its own way: this one has no window |
| `tmux` or `screen` | Nothing: no app owns it, so it is no button |
| A server | Nothing: it is no button |

**The first click on a session in iTerm brings up a question of macOS**, whether Notch Hub may control iTerm, with our words on what for. It is never asked before that click. iTerm comes to the front at once, as it always did; after "Allow" the tab is chosen too. After "Don't Allow" every click brings only iTerm to the front. The settings then say so in one line under Sessions, "A click cannot choose the tab in iTerm.", with a button to Automation in System Settings, where it can be changed at any time.

When the tab cannot be told for certain, or iTerm does not answer within two seconds, only iTerm comes to the front.

Status: built on 2026-12-29 for iTerm2 3.7. Terminal, Ghostty and Warp are to follow.

## How it is built

The target `SessionOpening`. It knows no agent.

| Part | Its job |
| --- | --- |
| `SessionOpener` | Finds the app that owns the session, up the line of the processes that started one another, and takes the link, the tab or the app |
| `SessionHost` | The session in whose window another is seen: up the line of the processes, the last one that is itself a session on this Mac. One with a link of its own is its own |
| `TabChooser` | What a click does and when: one at a time, away from the main thread, two seconds, the question of macOS, and the app in front in any case |
| `TerminalTabs` | The port: the bundle id of a terminal, the consent for it, and "show the tab that has this terminal" |
| `ITermTabs` | The same for iTerm. Another terminal is one more such type and one entry in `known` (`AgentsWiring.swift`) |
| `EventLine`, `ScriptObject`, `AppleEvents` | Apple events: a conversation that has an end, the names of objects in it, and macOS |
| `TerminalFinding` (`SystemWatch`) | The terminal of a process, from the kernel |
| `TabAccess` (`App`) | What the settings say |

- **From the session to its tab:** the kernel tells the terminal of the session's process at the moment of the click, as `/dev/ttys003`; anything of another form counts as none. iTerm is asked for all its sessions and then for the `tty` of each. Exactly one has to have it. Then its window is taken out of the Dock if it is there, and tab, session and window are told `select`, in this order, so that nothing comes forward before it is right. Only then iTerm is brought to the front: macOS goes to the Space of the window that is in front.
- **Events and no script.** They are addressed to the process of iTerm that runs, so an iTerm that does not run is never started. There is no source text into which anything could be put.
- **iTerm names each session with its tab and window**, the session and the window by an id, so another order of the windows meanwhile leads to no wrong one.
- **Two ends of the two seconds:** each event may take only what is left of them, and a clock beside it brings the app to the front even if macOS itself does not come back.
- **The question** is asked by one call (`AEDeterminePermissionToAutomateTarget`), and the events themselves are forbidden to ask. While it stands, a click brings the app to the front and asks nothing again. After a yes the terminal is looked up once more: if the process or its start is another, the session is over and no tab is chosen.
- **Consent belongs to the signature.** macOS keeps it for the identifier and the certificate, so by the rules it stays over a new version and a new build with the same certificate. A build without one is another app each time, and is asked about anew; so is a change between the app from the site and a build of one's own.
- The app has the entitlement `com.apple.security.automation.apple-events`; its helpers do not, and `build-app.sh` checks both. An app signed without a team of Apple's has one more ([updates.md](updates.md)), so there are two files of entitlements.

**In the log**, one line for each click on a session in a terminal, without names or numbers of tabs: `tab chosen, 40 ms`, `tab notThere`, `tab ambiguous`, `tab late`, `tab failed(-1743)`, `consent undecided`, `consent refused`, `asked the user: given`. To read it: `log stream --predicate 'subsystem == "com.rubilax84.notchhub"'`.

## Performance and security

- Nothing runs before a click. A click costs one look at the kernel, one event for the list, one for each session in iTerm and four or five to show the tab. The settings ask macOS for the consent when their window is turned to.
- macOS grants control of iTerm as a whole, which is more than is used. The hub asks for the sessions, their `tty` and whether a window is minimised; it tells to select, and to take a window out of the Dock. It never reads contents, names or commands, and never sends text: the code has no words for that.
- A session on a server never leads here: its process number is one of another computer.
- The most a wrong answer can do is to show another tab. Nothing is answered or typed there.

## Known gaps

- Not yet tried with the real iTerm: that needs the consent of a person. Tried on 2026-12-29 with a small scriptable app that has iTerm's codes, handing it the events inside its own process: Cocoa understood all of them, and its answers are what the stand-in of the tests gives.
- After iTerm was quit and has taken up its sessions again, they no longer descend from it but from a server of its own. Then no app is found and the session is no button, as before.
- With `tmux -CC` the tabs of iTerm show what runs in `tmux`: such a session is no button. A session buried in iTerm has no tab to be found.
- A session in a hotkey window of iTerm: whether it comes down is not tried.
- With "When switching to an application, switch to a Space with open windows" turned off in System Settings, macOS may stay on its Space.
- While iTerm does not run macOS does not tell the consent: the settings then say nothing, or what they knew before.

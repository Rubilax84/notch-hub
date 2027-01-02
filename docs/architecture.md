# Notch Hub: architecture of version 1

Status: the notch, the pill, the session list and the card that answers requests work. The app starts the engine (`Transport`, the broker) itself; the plugin with `notch-hook` is built beside it and installed by hand ([README](../README.md)); without it no request reaches the app.

## Product

The MacBook notch becomes a hub for what is running on the Mac. Version 1 has one feature, coding agents:

- live sessions of Claude Code, from every config folder the user has turned on, of Codex and of Antigravity;
- a permission request is shown in the notch and can be allowed or denied there;
- when nothing is going on, the notch looks like an ordinary notch.

Later features (print farm, file shelf) are not built and have no code prepared for them. The only thing done for them now is a border: the notch shell knows nothing about agents.

The look follows [design.md](design.md).

### Several displays

There is one hub and one state. Each display only shows a part of it.

| Situation | What is shown |
| --- | --- |
| Quiet | An ordinary notch on the MacBook, nothing elsewhere |
| Sessions running | A symbol and a count on the MacBook, a small pill on external displays |
| A request arrives | The card opens on the display with the pointer; the others show a dot |
| Lid closed | Everything is in the pill |
| A display goes away with an open card | The card moves to a remaining display and its click guard restarts |
| Full screen app on an external display | No pill there; a card goes to another display. With no other display there is no card, and Claude asks alone. The notch stays: the strip beside the camera is black and empty then |

The card does not follow the pointer once it is shown, and the next one in the queue comes up on the same display. Neither the pointer leaving nor a click elsewhere closes it: it ends as described in step 6 below. If the overview or a page was open there, it comes back afterwards. Exactly one display has working buttons; the others still open the overview.

## Rule that everything else serves

**The app may fail to answer, but it must never answer wrongly.** A missing app, an error, a timeout or a doubt all end the same way: the hook prints nothing and Claude's own dialog decides.

## The frame

**The hub is a place, not an app about agents.** Whatever it can do is a module; agents are the first one. The frame knows a module only by its interface:

| A module may have | Asked by the hub | Without it |
| --- | --- | --- |
| `glance` | What would you put beside the camera now, and how urgent is it? | It is never beside the camera |
| `happenings` | What has come to be so and was not seen yet? | The edge of the notch never lights up for it |
| `glow` | Is something so that a calm light should stay around the closed notch? | It never glows for it |
| `openNote` | Your words were clicked: can you open that very thing? | A click leads to its page |
| `section` | Which tiles do you have for the overview, and what is on the page behind them? | It is not in the open hub; one without tiles at the moment is left out as well |
| `attention` | Is there something that cannot wait? | It never opens the hub |
| `spoken` of a happening or of what wants attention | What may be said aloud of it? | The voice says nothing of it |
| `phone` of the same | What may be told of it on the phone? | Nothing is sent of it |
| `run` | Work until you are cancelled; the user can switch a module off at any time | Every module has it |
| `lack` | Asked by the settings: what do you need on this Mac and do not have? | It needs nothing |

A module says **what** it has, never **where** it goes or that it comes before another. `Arbiter` decides: beside the camera the most urgent, among equals the first in order; a page that wants attention stays until it is over. `TileGrid` lays the tiles out, two halves in a row. `ModuleHub` runs the modules, knows which page is open on which display (`OpenPages`), and makes one `HubSignal` of them for the shell. The order of the modules is one list in `App`.

**To add a module:** a target for its rules and views, a factory that returns a `HubModule`, one line in `App`. Nothing in `NotchShell`, `HubKit` or another module changes. When it seems that something must, the interface is wrong: that is mended first.

What is expected to change, and where that stays:

| Change | Touches |
| --- | --- |
| A new module, or one less | One line in `App` |
| Another agent | An adapter, one line in its module |
| A new form of glance (a picture, a ring) | `Glance` and the row that draws it |
| Another rule of who comes first | `Arbiter` |
| The look of all modules: colours, tiles, rings | `HubStyle` |
| Another arrangement of the tiles | `TileGrid` |
| Order and choice of modules by the user | `App` makes the list from settings |
| Another form of the hub, or a new kind of display | `NotchShell` |
| Outside programs ([clients.md](clients.md)) | They become modules, made at run time |

## Modules

One Swift package. Arrows are compile-time dependencies.

```mermaid
flowchart TD
  App[App: composition root] --> Shell[NotchShell]
  App --> Kit[HubKit]
  App --> Agents[AgentsFeature]
  App --> LimitsF[LimitsFeature]
  App --> Sources[ClaudeLimits, CodexLimits, AntigravityLimits]
  App --> Adapter[ClaudeAdapter]
  App --> Others[CodexAdapter, AntigravityAdapter]
  App --> Opening[SessionOpening]
  Opening --> Core
  Opening --> SystemWatch
  Adapter --> SystemWatch
  Others --> SystemWatch
  App --> Transport
  App --> Load[LoadFeature]
  App --> MacLoad
  App --> MacPower
  MacPower --> KeepAwake
  Load --> KeepAwake
  Load --> LoadCore
  Load --> Kit
  Load --> Shell
  MacLoad --> LoadCore
  Agents --> Core
  Agents & Adapter & LoadCore & Limits & CodeHosts --> VisibleText
  Agents --> Kit
  Kit --> Shell
  Kit --> Style[HubStyle]
  Agents --> Style
  Load --> Style
  LimitsF --> Style
  Agents --> Shell
  LimitsF --> Limits
  LimitsF --> Kit
  LimitsF --> Shell
  Sources --> Limits
  LinkF[LinkFeature] --> AgentLink
  ClaudeLink --> AgentLink
  ClaudeLink --> ServerSetup
  ClaudeLink & Sources --> ClaudeProgram
  CodexLink --> AgentLink
  CodexLink & Sources --> CodexProgram
  CodexLink --> ServerSetup
  ServerSetup --> RemoteHosts
  SparkleUpdates --> UpdateFeature
  UpdateFeature --> Kit
  UpdateFeature --> Shell
  UpdateFeature --> Style
  Adapter & Others --> HookRequests
  HookRequests --> Core
  HookRequests --> Transport
  Sources --> Programs
  App --> CodeF[CodeFeature]
  App --> Hosts[GitHubCode, GitLabCode]
  App --> MacNews
  CodeF --> CodeHosts
  CodeF --> Kit
  CodeF --> Shell
  CodeF --> Style
  Hosts --> CodeHosts
  Hosts --> HostPrograms
  Hosts --> Programs
  HostPrograms --> Programs
  MacNews --> CodeHosts
  Adapter --> Core
  Adapter --> Transport
  Adapter & Others --> RemoteHosts
  RemoteHosts --> Transport
  SSHLine --> RemoteHosts
  Hook[notch-hook, notch-hook-claude] --> Transport
  App --> QuarF[QuarantineFeature]
  App --> Envai[EnvaiAdapter]
  QuarF --> Quarantine
  QuarF --> Kit
  QuarF --> Shell
  QuarF --> Style
  Envai --> Quarantine
  Envai --> Programs
  Envai --> SystemWatch
  Envai --> Transport
  Envai --> VisibleText
  EnvaiHelper[notch-envai] --> Transport
  Shell --> SpokenWords
  Shell & Agents --> PhoneWords
  PhoneWords --> SpokenWords
  App --> Reaching
  App --> PhoneRelay
  App --> Presence
  Reaching --> PhoneWords
  Reaching --> Presence
  PhoneRelay --> PhoneWords
  MacQuiet --> Presence
  Kit & Agents & Load & LimitsF & CodeF & QuarF & UpdateFeature --> SpokenWords
  App --> Announcing
  App --> MacQuiet
  App --> VoiceProgram
  App --> VoiceModel
  Announcing --> Speech
  Announcing --> SpokenWords
  MacQuiet --> Announcing
  VoiceProgram --> Speech
  VoiceProgram --> VoiceTalk
  Voice[notch-voice] --> VoiceTalk
```

| Target | Its one job | It changes when | Must not know |
| --- | --- | --- | --- |
| `VisibleText` | How a text is written so that all of it is seen and none of it passes for something else (`visible`, `visibleInLine`), and the milder rule for words that are only read (`Prose`) | a character is found that deceives | everything else |
| `Core` | Sessions, requests and the rule "one decision per request" | the rules of answering change | AppKit, files, sockets, Claude |
| `ClaudeAdapter` | Translate Claude's hook JSON and session files | Claude changes a format | windows, views |
| `HookRequests` | Take in what `notch-hook` brings, and send the answer back | agents share more or less of the hook | which agents there are, views |
| `CodexAdapter`, `AntigravityAdapter` | Translate the files in which each keeps its sessions, and Codex's requests ([integrations.md](integrations.md)) | that app changes a format | each other, views |
| `SessionOpening` | Take the user to a session: its app, and in iTerm, Terminal, Ghostty and Warp its tab ([open-session.md](open-session.md)) | a terminal, or what macOS asks for it, changes | any agent, views |
| `SystemWatch` | Tell when files change and processes end, which programs run, what they hold open and in which terminal | macOS changes | any agent, views |
| `Transport` | Carry framed bytes over a Unix socket and check the peer. What runs in an `onCancel` or `onTermination` never waits for a queue or for a lock under which somebody is woken: the runtime holds the task meanwhile, and both would wait for ever. So `SocketServer.serve` stops from a cancellation without waiting, and is over when it returns | the channel changes | what the bytes mean |
| `notch-hook`, `notch-hook-claude` | stdin to socket to stdout. The second is Claude's: the same source, with the time it waits. Codex keeps the first as the user has trusted it ([connect.md](connect.md)) | almost never | Claude's format, decisions |
| `RemoteHosts` | Requests and sessions from another computer: the messages, one connection, keeping it up; the ports for lines, commands and setting up ([remote-sessions.md](remote-sessions.md)) | the messages or the rules of connecting change | `ssh`, programs, any agent, views |
| `ServerSetup` | Put the helper on a server and have the agents there take in the plugin, or take all of it away ([remote-sessions.md](remote-sessions.md)) | what is put there changes | `ssh`, any agent, views |
| `SSHLine` | Carry bytes to another computer, or run a command there, by the user's own `ssh` | `ssh` or how we start it changes | what the bytes mean, the hub |
| `helper/` | On a server: hooks to `ssh` and back, the files of the sessions as they are, and of the long ones of Codex a few fields | almost never | what a request or a file says, decisions |
| `NotchShell` | Notch shape, windows, displays, opening and closing | the look or the display rules change | modules, agents |
| `SettingsWindow` | The window of the settings and its tabs ([settings.md](settings.md)) | the way settings are shown changes | what is set in a tab |
| `HubStyle` | The parts every module draws with: palette, tile, badge, ring, wave, bar, exact text | the look changes | anybody: beside SwiftUI it has only `VisibleText` |
| `HubKit` | The interface of a module, and one hub made of many | a module needs another way to speak | any module by name, how a display is shaped |
| `AgentsFeature` | Tiles and page of the sessions, and the request card | the agents screen changes | sockets, files, Claude's formats |
| `LoadCore`, `MacLoad`, `LoadFeature` | The load of the Mac: rules, reading, view ([mac-load.md](mac-load.md)); the last one also draws the choice of `KeepAwake` | its figures change | each other's part, agents |
| `KeepAwake` | When the Mac is kept awake, and the ports for power, work and the request to macOS ([keep-awake.md](keep-awake.md)) | the rule changes | macOS, agents, views |
| `MacPower` | What this Mac runs on, and the request not to sleep | macOS changes | the rule, agents, views |
| `Limits` | Which figure of an allowance counts, and the port they come through ([limits.md](limits.md)) | the rules of limits change | any agent, programs, views |
| `Programs` | Find a program, ask it something and end it | starting programs changes | any agent, what the answer means |
| `ClaudeLimits`, `CodexLimits`, `AntigravityLimits` | Ask one program and translate its answer | that program changes | each other, views |
| `ClaudeProgram` | Start Claude Code for one of its logins, and tell whether somebody works with it | how Claude is told its login, or where it keeps its sessions, changes | what it is asked, the hub, views |
| `AgentLink` | The port for connecting an agent to the notch ([connect.md](connect.md)) | what the hub must know of a login changes | any agent, programs, views |
| `CodexProgram` | Tell whether somebody works with Codex | where it keeps its sessions changes | what it is asked, the hub, views |
| `ClaudeLink`, `CodexLink` | Have the agent take in the plugin, or give it up, by its own commands, here and on a server | those commands change | each other, views, the hub |
| `LinkFeature` | Offer the connection and show how it went | the offer changes | Claude, programs |
| `UpdateFeature` | The port to whoever updates the app, and the line in the hub ([updates.md](updates.md)) | what is shown of an update changes | Sparkle |
| `SparkleUpdates` | New versions by Sparkle | Sparkle changes | views, the hub |
| `LimitsFeature` | When to ask, and the lines and the gauge | the limits screen changes | programs, formats |
| `CodeHosts` | What a request or a build says, what is new, when to ask, and the ports ([code-hosts.md](code-hosts.md)) | the rules of requests and builds change | any host, programs, views |
| `HostPrograms` | Ask an API through a program that signs in by itself | such programs print answers in another way | any host, what the answer means |
| `GitHubCode`, `GitLabCode` | Ask one host and translate its answer | that host changes | each other, views |
| `MacNews` | Tell when asking is of use: display and network; and when another try to reach a server may go better (`NetworkNews`) | the Mac tells it in another way | hosts, views |
| `CodeFeature` | Asking in time, the tile, the page and the glance | the code screen changes | programs, formats |
| `Quarantine` | What a thing in quarantine is, and the port to whoever keeps it ([envai.md](envai.md)) | what is told of it changes | envai, views |
| `EnvaiAdapter` | Ask envai, translate its answer, and answer what it asks | envai changes a format | views, requests of agents |
| `notch-envai` | Carry envai's question to the app and the answer back | almost never | what the bytes mean |
| `QuarantineFeature` | The card, the tile and the page of the quarantine | that screen changes | envai's formats, programs |
| `SpokenWords` | What may be said aloud of something, and which names ([voice.md](voice.md)) | the rule for names changes | who says it and when, any module |
| `Announcing` | What is said and when, several at once, and the reasons to be quiet | these rules change | the hub, macOS, programs, any module |
| `MacQuiet` | Whether this Mac asks for quiet: lock, sleep, microphone, output, VoiceOver | macOS tells it in another way | what is said |
| `Speech` | The port for saying a sentence aloud | what the hub must know of speaking changes | programs, the model, views |
| `VoiceProgram` | Have `notch-voice` say it, and bear whatever goes wrong there | the lines to it, or how it is started, change | what is said and when, the model |
| `VoiceTalk` | The lines between the hub and `notch-voice` | a message is added | what is done with them |
| `notch-voice` | Turn English text into speech and play it, in a process of its own that ends by itself | the model, a library or the sound of macOS changes | the hub, the network |
| `VoiceModel` | The file of the model: whether it is there, fetching it, taking it away | where it comes from or lies changes | what is done with it, views |
| `PhoneWords` | What may be told on the phone of something, and which names ([phone.md](phone.md)) | the relay knows another kind of thing, or the rule for names changes | who sends it and when, sentences, any module |
| `Presence` | Whether somebody is at the Mac: the lock and the last input | macOS tells it in another way | what is done with that |
| `Reaching` | When something is sent to the phone, and several as one | these rules change | the hub, the relay, macOS, any module |
| `PhoneRelay` | The line to the relay, and the file with the secret | the routes of the relay change | what is sent and when, views |
| `App` | Create the objects and connect them | a part is added | any rule of its own |
| `relay/` (not in the app: a Cloudflare Worker) | Bring a fixed sentence to the linked chat in Telegram ([phone.md](phone.md)) | a route, a sentence or Telegram changes | the app, requests of agents, anything somebody else wrote but for one name |

The plugins for Claude and Codex that register the hook are packaging, not a module.

## Contracts

Names may change in code; the split may not.

```swift
// Core
protocol SessionSource: Sendable { var source: AgentSource { get }; func reports() -> AsyncStream<SourceReport> } // docs/integrations.md
protocol RequestSource: Sendable { func events() -> AsyncStream<RequestEvent> }
enum RequestEvent { case arrived(IncomingRequest), closed(RequestID) }
/// One per connection. Used at most once.
protocol ReplyChannel: Sendable {
  func send(_ answer: Answer) async -> Delivery
  func release()                               // lets the hook go without an answer
}

/// What is asked, and what can be said to it: docs/questions.md. An option is named by its place.
enum Ask { case leave([Part]), questions([Question]), plan(Plan) }
enum Answer { case allow, deny, chosen(Choices), approvePlan, keepPlanning }
enum Delivery { case sent, gone, uncertain }   // never "allowed": a write does not prove Claude applied it

enum CardKind {
  case answerable(deadline: ContinuousClock.Instant)   // while it is behind another: the last moment its asker waits
  case notice(NoticeReason)                    // no buttons, the hook is already released
}

/// The only owner of open requests.
actor RequestBroker {
  func follow(_ source: some RequestSource) async              // at its end it lets go what came by it, and nothing else
  func decide(_ id: RequestID, _ answer: Answer) async -> Delivery   // one that does not fit what was asked is not passed on
  func leaveToAgent(_ id: RequestID)
  func releaseAll()                            // screen lock
  func setAccepting(_ isAccepting: Bool)       // shut, every request goes back at once
  func update(_ sessions: [Session], of source: AgentSource)   // says nothing about the requests of another source
  func snapshots() -> AsyncStream<[RequestCard]>
}

// NotchShell
/// All that the shell is told. It does not know who says so.
struct HubSignal { var title: String; var glance: Glance?; var happenings: [Happening]; var glow: Color?; var attention: Attention? }
/// One symbol and a few characters, and the words below. Urgency: news, ongoing, warning, waiting.
struct Glance { var urgency: Urgency; var symbol: String; var color: Color; var text: String?; var words: String?; var label: String; var note: Note?; var progress: Progress? }
/// Something that has come to be so, for as long as it is and nobody has seen it. The shell lights its edge up once for each new one.
struct Happening { var what: String; let time: Time?; let weight: Weight; let color: Color; var spoken: Spoken?; let phone: PhoneFact? }
/// Who decides that it is new, for the light and for whoever listens, by a clock that stands still while the Mac sleeps. What it keeps over a new start names nothing.
struct Novelty { init(_ last: [String], keep: ([String]) -> Void) }
/// Something that cannot wait: the shell opens for it by itself and names it in the top row. Its owner draws the rest.
struct Attention { var id: UUID; var title: String; var detail: String?; var announcement: String; var spoken: Spoken?; let phone: PhoneFact? }
/// Hears all that is new and how it stands, also while the hub does not light up; that the overview was opened; and a click in what is open. Several may: `join` and `leave` of the shell, which holds none of them.
protocol HubAudience: AnyObject { func hear(_ news: HubNews); func opened(); func clicked() }
/// What may be said of it. Two are the same when topic, subject and crowd are: another sentence is no change of the signal. docs/voice.md
struct Spoken { let topic: Topic; var subject: String?; let crowd: Crowd?; let gather: () -> Void; let phrase: () -> SpokenPhrase? }
/// What may be told of it on the phone. The names of the session and of the project are found out when it is sent. docs/phone.md
struct PhoneFact { let thing: Thing; var session: SessionName?; var project: PhoneName? }   // Thing: agent(Agent, Matter), build, review, start(Agent?); Matter: waits(What?), failed(Why?), test
enum HubPage { case overview, attention }
/// The content names itself in the top row and may offer a way back, as in a navigation stack. Attention keeps its own title.
extension View { func hubTitle(_ text: String?, back: (() -> Void)?) -> some View }
/// A line in the menu of the hub, handed over by `App`. The hub closes before it runs.
struct MenuCommand { init(_ title: String, staysOpen: Bool, isThere: () -> Bool, action: @escaping () -> Void) } // there only while it is of use
/// From the opening of the overview on one display to its closing, in the environment. An open page belongs to one visit.
struct HubVisit { let display: CGDirectDisplayID }

// HubKit. A part a module does not have is nil.
struct HubModule { let id: ID; let name: String; let changes: ModuleChanges; let run: () async -> Void
  let glance: () -> Glance?; let happenings: () -> [Happening]; let glow: () -> Color?; let openNote: (_ id: String) -> Bool; let section: ModuleSection?; let attention: ModuleAttention?
  let opened: () -> Void } // somebody has opened the hub, also where this module has no tile
struct ModuleSection { let tiles: () -> [ModuleTile]; let seen: () -> Void; let closed: ClosedTiles?; let page: ((_ dismiss: () -> Void) -> AnyView)? }
struct ModuleTile { let id: String; let width: Width; let tint: Tint; let opensPage: Bool; let label: () -> String; let putAway: (() -> Void)?; let content: (_ dismiss: () -> Void) -> AnyView }
/// The way back to what the user has put away: "Show Closed Items" in the menu, for all modules at once.
struct ClosedTiles { let areThere: () -> Bool; let show: () -> Void }
struct ModuleAttention { let current: () -> Attention?; let content: (_ dismiss: () -> Void) -> AnyView }

/// What the user has seen and is done with, until it stands otherwise or anew. Knows nothing of what the things are; `App` has the settings keep it.
final class PutAway { func put(_ id: String, _ what: String, since: Date?, at: Date); func has(_ id: String, _ what: String, since: Date?) -> Bool; func takeBack() }

/// Pure functions: every row of the display table is a test without a display.
enum PlacementPolicy { static func place(on: [Screen], signal: HubSignal, pointer: CGPoint, current: Screen.ID?) -> Placement }
enum NotchModeReducer { static func reduce(_ mode: NotchMode, _ event: NotchEvent) -> NotchMode }
```

`IncomingRequest` carries its own `ReplyChannel`, so an answer cannot travel down another request's connection. Sessions and requests are separate ports: a request may arrive before its session is known.

## A request, step by step

1. Claude starts `notch-hook`. It checks the signature of the listening app **before** sending anything, then sends raw stdin, `CLAUDE_CONFIG_DIR` and `CLAUDE_CODE_ENTRYPOINT`, how long it waits, and who asks, if its command line says so (`--patience 670`, `--agent codex`): a project could set a variable.
2. The app acknowledges (target 300 ms). No acknowledgement: the hook exits with 0 and no output.
3. `ClaudeAdapter` decodes the request. Anything unknown, with a name twice in one JSON object (readers do not agree on which counts), without a folder, too large to show in full (over 64 KB of text, tool and folder included), or from a client that step 1 has not proven becomes a notice. A question (`AskUserQuestion`) or a plan (`ExitPlanMode`) gets a card of its own where it can be answered truly, and else a notice: [questions.md](questions.md). With the request goes the way its answers are written (`AnswerWording`).
4. `RequestBroker` admits it under the id of its connection. Claude gives no `tool_use_id`, so session and command are never used to match an answer.
5. On a click the broker checks the deadline and consumes the id, both before its first `await`, then writes once. No retry.
6. The card ends on: an answer, "Leave to Claude", its deadline, a closed connection, the end of the session, sleep, screen lock. A session seen leaving `waiting` turns the card into a "Check in Claude" notice; news that began before the request came is about an earlier one and does not count. That notice stands 8 s, and goes at once when a later list has the session at work: whoever has answered there need not look again. A question or a plan whose time is up says so for 8 s ("Answer in Claude"), as soon as it is in front, unless its session has left `waiting`. Any other notice ends when its session leaves `waiting`, or after the time of a permission of its agent. The end of a card may be a tenth of a second late, for macOS to wake for it together with other work; a click is held against the clock, not against that timer.
7. An answer that was `sent` takes the card away. After `gone` or `uncertain` the card says in one line to check in Claude, behind any request that can still be answered, until it is dismissed or the time of a card is over.

The time of a card runs from when it is in front: 60 s, for questions and plans ten minutes. It never goes past what the asker waits, which the hook says with the request; for Codex, whose own question comes only after the hook, that is 20 s. The app is the first to be done with a request, then the hook gives up, and the agent would end it only after that: [the table](questions.md#how-long-a-card-stands).

## SOLID

- **S** Each target has one reason to change (the table above). Requests have one owner, the broker; `RequestStore` mirrors its snapshots and forwards clicks, `CardQueue` keeps the order, `ClickGate` decides whether a click counts, `CardProgress` what it means.
- **O** Another agent is a new adapter behind `SessionSource` and `RequestSource`. Another module is a new target and one line in `App`. Neither edits `Core`, `HubKit` or `NotchShell`.
- **L** A `ReplyChannel` that cannot deliver returns `gone` or `uncertain`, it does not throw or pretend. A source that cannot tell something leaves it out, it does not guess. One contract test suite runs against the real and the fake implementation.
- **I** The list needs only sessions, the card only requests, the shell only the signal. A module gives only the parts it has.
- **D** The frame depends on the interface of a module, and so do the modules. `Core` declares the ports, outer targets implement them, `App` alone names concrete types.

Left out on purpose (YAGNI): modules loaded at run time, settings for things nobody has asked to change.

## Performance

- No polling. Session files are watched with file events; the displays and sleep report changes themselves.
- One short process per permission request, one at each word of the user to Claude and at the end of each of its turns, however it ended, and one for a question at its end in the Claude app; none for any other tool call. One timer of half a second when a turn of Claude ends.
- Animations run only while something moves; a quiet notch draws nothing. While the displays sleep an open surface leaves its overview or page out (`SurfaceModel.isAwake`): it stays open, nothing in it counts as seen, and a request is not touched. The open hub with the Mac measured each second is in [mac-load.md](mac-load.md).
- The hook takes about 6 ms when the app is not there and about 10 ms with the check of the signature and an answer, on the Mac of 2026-12-27 (the first start after a build, about 0.2 s).
- A light and a surface that go are windows, and AppKit keeps a window for as long as it is animated. With the displays asleep an animation goes on until they wake, so `NotchPanel.fadeAway` ends it itself; else each light would leave about 0.25 MB until then.
- A signal that leaves the window its size lays nothing out (`SurfaceWindow.fit`): what is new is laid out once, when it is drawn.
- Under load, release build, off the displays, 2027-01-01 (M5): 30 sessions of Claude of which 20 change twice a second cost 2 to 4% of a core for reading their files and 0.2 ms for each list that the hub is told. Ten sessions of Codex with 200 MB each take 0.3 s at the first look and 1 ms at each later one.
- To measure before release: CPU at rest close to 0%, memory after a day.

## How sessions are read

- `ClaudeConfigFolders` finds `.claude` and `.claude-<profile>` in the home folder. A watch on the home folder's own list of files (not on what is inside its folders) notices one that is made or removed later.
- `ClaudeSessionSource` reads `sessions/<pid>.json` in each: name, folder, status, times. Transcripts and the keys beside these files are never opened.
- A session started to print one answer (`claude -p`, or an SDK) is a background session and is left out of the list, unless it waits for the user or the settings ask for all. Its file does not tell: started from another session it carries that one's `entrypoint`. So the arguments of its process are looked through for `-p` and go no further. The broker and the cards know it all the same.
- A Claude that the hub has started itself, directly or through another program, is not a session: it is only asked something ([limits.md](limits.md)). Its ancestors and its arguments are looked at once for each process (`SessionOrigins`): they do not change while it runs, and with many sessions at work the folder is read up to seven times a second.
- A session counts as live when its process runs and started at the recorded time, since process ids are reused. The end of a process is watched too: a killed session leaves its file behind.
- A folder that is closed to us, or whose files nobody understands while their processes run, is a failure, not an empty list ([integrations.md](integrations.md)). Reading it again waits for a change, and longer after each failure, up to 8 s; other folders are read as ever.
- A file caught half-written keeps its last state. A status word we do not know is shown as "Unknown". `shell`, seen while a command of Claude went on after its answer, is "In background"; nothing of Claude's documents says what it means.
- **Claude in its app writes `idle` while a command goes on** (seen in 2.1.358), so the hub looks for the command itself (`CommandWatch`): a child of the session's process with `/shell-snapshots/` in its arguments, which every command of Claude has and the servers of its tools have not. The arguments go no further. Only idle sessions are looked at, when their folder has changed, and the system tells of the end of the command, so nothing is polled. Then the session stays "In background" for 5 s more: Claude mostly goes on by itself with what came of it, and "Done" would be told too early. A server that was left running keeps its session there until it ends. What Claude watches with its Monitor is such a command too. While a helper of the session or a workflow still runs Claude writes `busy`, in a terminal and in its app. Sessions on other computers have only what their file says: one of an app there, not of a terminal, is "Done" while its command still runs. `Stop` would tell that it runs, but nothing tells for certain that it is over: one that the user has ended brings no hook and no change of the file.
- "Done" is ours, not Claude's: work was seen to end, and the user has not put the result away. A turn that ended by an error looks the same in these files; that is told by a hook, and so is one that was broken off.
- **"Stopped" is what Claude's hook `StopFailure` tells** ([connect.md](connect.md#a-turn-that-was-stopped)): a turn has ended by an error or a limit, and not because the user broke it off. It brings the session and one word, and `ClaudeStop` makes a cause of ours of that word: too many requests, billing, sign in again, or none. That a limit is used up is not said: Claude has the same word for that and for too many requests at once. Of [Codex](integrations.md#a-turn-of-codex-that-an-error-has-ended) and [Antigravity](integrations.md#a-turn-of-antigravity-that-an-error-has-ended) their own files tell it, of Codex on a server from helper 8 on.
- **A turn that was broken off** is told by the hook `Interrupt` ([connect.md](connect.md#a-turn-that-was-broken-off)). By the user: the session rests, without a result, as if it had been put away (`TurnMarks`), and no question of that turn is open. By anything else: "Stopped", "It was interrupted". Where an error was told of the same turn too, the error counts.
- **The end of a turn of Claude comes to the list half a second late** (`SettledEnds`, `FreshEnds`). Claude starts these hooks only once its file tells of the end, and without that moment a turn that Esc has ended would be "Done" first, with its light: three of four were when it was tried. Until then the session is told as it was. Whoever goes on meanwhile was never at rest. All else comes at once, and the broker, which looks at the same lists, hears of the end at once too: a request does not wait for it.
- **The word and the end are joined in `SessionTracker`** by session and time, whichever comes first (`StopNotes`). Here the word comes within 0.1 s after the end that the file tells, on a Mac with little to do; one that is later than the half second still changes the row; from a server the list comes later. The word counts from 0.5 s before the end to 5 s after it, by the clock of this Mac. It is never joined with a turn that works, nor with one that ends outside that time: when something was typed meanwhile, Claude begins the next turn before the hook has said a word, and the stopped one is then not told of, as a finished one would not be. So it is at Esc with a message that waits: the file never says that the turn is over, and the word comes when the next one works already. A turn that begins and is over within half a second of such a word would be taken for the stopped one.
- A turn that was stopped while a command of Claude still runs is "In background" until that is over, as a finished one is, and "Stopped" then, unless Claude begins a new turn with what came of it.
- **"Asks" is what the Claude app's own tool says at the end of a turn** ([connect.md](connect.md#a-question-at-the-end-of-a-turn)). The word comes while the turn still goes on, so `NextSteps` keeps it and it is open once the session rests, also while a command still runs. It ends with the next turn: one that works or waits and began after the question, or one so short that only a later end tells of it. A permission in the middle of a turn begins no new one. A turn that was stopped is "Stopped". The question is kept in memory only, 64 at most: after a new start of the app the session is "Done". One that is put away, or whose session was opened from the hub, comes back by "Show Closed Items" until the next turn.
- **A result stays until the user puts it away** (`SessionTracker`), the session goes on (works, waits, runs something in the background) or it is over. That the hub was open quiets the closed notch and its edge, and nothing else. A click clears the turn that was drawn, by the time of its end: one that has ended since stays. An idle session without a result is still in the list when idle ones are shown, so nothing leads back to it and "Show Closed Items" does not count it.
- **What is kept of it** (`TurnMarks`, "finishedTurns" in the settings of the app): for each session the end of its last turn, why it was stopped if it was, and whether its result was put away or the user had broken it off, under a digest of agent, computer, session and process; 200 at most, for 30 days. So a new start of the app, a lost connection or a sleep takes no result away and brings none back. The process is in it because a session that is ended and resumed shows no old result. The end may differ by 10 s: the clock of a server is read anew with each connection. What comes back this way is no news, so the closed notch stays quiet. It is not `PutAway` of `HubKit`, which knows only what is gone and keeps names, nor `Novelty`, which forgets after ten minutes.
- A session open in two places at once has one state: the busier place speaks, and of two alike the later.
- A turn that ends while nobody looks (the app is off, a server is out of reach) is not told as "Done": that it worked was not seen. Nor as "Stopped": the hook finds nobody, and keeps nothing.
- A click on a session of the Claude app opens that session, by the link the app gives out for use outside it (`claude://claude.ai/epitaxy/<id>`). It only shows the session. It is not in the public documentation; if it stops working, the app still comes forward. In iTerm its tab is chosen; of another terminal or an editor the app comes forward, not the tab: [open-session.md](open-session.md). Inside `tmux` no app is found: such a session is drawn without a button, and where that shows only at the click, the page says that it has no window to open.

macOS has no public way to ask whether a display is in full screen. `CoveredDisplays` takes an ordinary window at the very top of a display as the sign, so with a menu bar that hides itself a maximised window hides the pill too.

## Security

- **Reading a request:** the socket is in a checked folder with mode 0700, and the hook checks the code of the listening app, by its audit token, against the requirement in `requirement.txt` beside it. With a certificate (`git config notchhub.identity <SHA-1>`, a free Apple Development one is enough) `build-app.sh` writes the hub's identifier and the team: any build of that team passes, and the plugin stays the same, byte for byte, until the hook itself changes. Without one it writes the hash of the very build it has made (`cdhash`); then the plugin has to be updated after every build of the app, and until then the hook stays silent. A named certificate that cannot be used ends the build, it never falls back. The helper is signed ad hoc in both cases, since a certificate would add the time of signing. No file or an unreadable one: nothing is sent.
- **Answering:** the press and the release of the mouse must hit the same request. Buttons are dead for 0.4 s after the front card, its layout or its display changes. A new request never replaces another one in front; behind it those of this Mac come before those of servers. It does go before a card that only tells something, which would hide it until its time is up; the buttons are dead then as after any change.
- **What is shown is what will run.** Nothing is cut silently: every field of a tool's input is in the request, and the folder it runs in stands on the card the whole way, with `~` for the home folder. What cannot be shown in full cannot be allowed, and what does not fit into the card has to be scrolled to its end before "Allow" works. Two steps see to it that two different texts never look the same:
  - `visible` in `VisibleText` spells out by number (`⟨U+202E⟩`) what is not seen or changes how others are seen: control, direction and invisible characters, other spaces than the usual one, more than two marks on a letter, any mark on something else, and the bracket `⟨` itself. In a name (`visibleInLine`) line breaks and tabs too. Every name that comes from outside goes through it, on the card and in the lists: of sessions in their adapter, of jobs, logins and models in the types that carry them.
  - It spells out as well what passes for a plain sign or digit and is none, such as the minus sign in `−−dry-run` or a Greek question mark for `;`. Which these are was measured (`LookAlikes.swift`): Unicode's list of what is mistaken for what, drawn beside the plain sign in the font of the card. The short dash "–" is among them, so it stands spelled out in the name of a session too. Curly quotes and the lines of tables are not: the first are told apart, the second stand in many a text.
  - `ExactText` in `HubStyle` draws commands, field names and the folder. Each character is drawn by itself in its stored order from left to right, so that letters written from the right turn nothing around; each row is as tall as its tallest sign. What this Mac has no picture of is spelled out there. What counts as one character but goes on without end, as letters of some languages do, is drawn in parts, so that nothing runs out of the box. Beside the text a line that begins has its number, when there are several, and a row that only goes on has an arrow; a space at the end of a row is a faint dot, a tab an arrow. These marks are drawn, not written: VoiceOver reads the text alone, and no text can stand in their margin.
  - A request nested more than 32 levels deep is a notice. That is found out before it is read (`JSONOutline`), since reading some 170 levels ended the whole app. The list a hook wraps its request in is looked at before too: a binary one of 64 objects at most (`SmallList`).
  - **A path that leads elsewhere says so.** A repository may hold a link, `NOTES.md` to `~/.zshrc`. The card adds "leads to" with the real place (`Links`), for each path a tool takes and each file of a patch. A disk elsewhere is not looked at: when it is gone, every other request would wait for it. It is looked up when the request comes: a program that already runs can change a link afterwards, and what a command does with its files nobody can tell.
  - A whole number that a `Double` would round is kept as it is (`JSONValue.long`).
  - A letter of another alphabet that passes for a Latin one is spelled out where its word could be read as a plain one: beside Latin letters (`gіthub.com` with a Cyrillic "і"), or when the whole word is made of such letters. Which these are was measured too (`LetterDoubles.swift`). Such a word stays as it is only right after a word that cannot be read as Latin, so that a text in Ukrainian or Greek can be read; in a name also before one.
  - Questions and plans are read and never run, and have [a rule of their own](questions.md#the-words).
- **The gate:** requests are taken in only while all of this holds: the user wants to answer from the notch, the module that draws the cards runs, a display has room for the hub, the Mac is awake, and the user's session is on the screen (`AnsweringGate`). When one of these ends, every open request goes back to Claude at once and new ones are not held for a moment. The socket stays open, since it is also the lock against a second copy. Changes are carried out one after the other and none is left out, so that off and on again still lets go. A locked screen lets go once and does not shut the gate: that sign is undocumented, and an unlocking never told would shut it for good.
- **Traces:** commands and file contents stay out of logs, errors and the disk. The closed notch and what VoiceOver says by itself tell only that something is asked.
- **Limits:** frame size (1 MiB to start), 8 KiB for what a hook of Claude only tells, 32 connections, 2 s to send a request, 64 cards of one source. When a client cannot be taken in, as with no file handles left, the server leaves its door for 1 s and tries again, for as long as it takes; open requests go on meanwhile, and whoever comes then is asked by Claude itself. Nothing on the screen says so. A second copy of the app is stopped by a lock taken before it touches the socket.
- **Not offered:** "always allow" and global hotkeys. A hotkey can hit a card nobody has read.

Accepted risks: whoever may sign with the certificate can make an app the hook trusts, and macOS lets the user decide which programs may. A process of the same user can forge a card or edit Claude's settings, since it already has those rights. The files in `sessions/` are undocumented and may change; then the list is to fall back to `claude agents --json`, refreshed on request and shown with its age (not built). Such a process can also draw over the notch without taking the clicks, as over any window of macOS, and send the cards back by saying that the screen was locked.

## Order of work

1. **Prove the hook with a throwaway script.** In the desktop app and in a terminal: is the dialog usable while the hook waits; is a late "allow" ignored after a "deny" in Claude; is the hook stopped; can two identical requests be mixed up; what do subagents, a resumed session and two config folders do. A client gets buttons only if it passes; the others get notices. If none passes, stop and decide again.
2. Signed hook, broker and the card. Tests: kill, freeze, second copy, wrong signature. Done.
3. The notch on the MacBook and the pill on other displays. Done, before step 2.
4. The session list. Done.
5. The plugin, turned on for one config folder at a time. Built by `build-app.sh` with a catalogue of its own (`dist/.claude-plugin/marketplace.json`), from which Claude Code installs it. Turned on for the main folder on the Mac of development.

## Step 1: what the hook test showed

Claude Code 2.1.358, 2026-12-27, a throwaway hook in a folder of its own that allowed one harmless command after a set delay.

| Case | Terminal | Desktop app |
| --- | --- | --- |
| The hook answers "allow" while the dialog is open | The dialog is usable meanwhile; the command runs, the dialog closes | The command runs |
| "Deny" in Claude, the hook still waiting | The hook gets SIGTERM at once; the command does not run | The same |
| The same, but the hook ignores SIGTERM | It is gone before its late answer; the command does not run | Not tested |
| Two identical requests in one message | Asked one after the other, each with its own hook | Not tested |
| Two subagents, the same command at once | Two hooks at once, told apart by `agent_id`; both were allowed, so a mix-up is not ruled out | Not tested |
| The terminal is closed | The hook gets SIGTERM | Not tested |

`CLAUDE_CODE_ENTRYPOINT` tells the clients apart (`cli`, `claude-desktop`). In the terminal the session file went `waiting`, then `idle`, along with the dialog. Not tested: "Yes" pressed in Claude, a resumed session, a second config folder.

## The built app, tried by a person

Claude Code 2.1.358 in a terminal, 2026-12-28, the installed plugin, each button pressed once on a harmless command.

| Button | What happened |
| --- | --- |
| Allow | Claude recorded "allow" from the hook; the command ran |
| Deny | Claude recorded "deny" with the reason "The user denied this in Notch Hub."; the command did not run |
| Leave to Claude | The hook ended with no answer; Claude's own question stayed open and nothing ran |

## Open

- The built app with a request from the desktop app, over a real sleep of the Mac, and with VoiceOver by ear.
- The cases of step 1 marked as not tested.
- The final values of 300 ms, 0.4 s and 1 MiB.

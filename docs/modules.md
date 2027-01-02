# Modules: how to add one

For whoever builds the next module, a person or an agent. The why is in [architecture.md](architecture.md), "The frame".

**The rule:** a new module changes nothing in `NotchShell`, `HubKit` or another module. If it cannot be done without that, stop: the interface lacks something. Mend the interface first, for all modules, in a change of its own.

## Steps

1. **Write down what it shows** in `docs/<name>.md`: in the closed notch, in the open one, when it is empty, what it costs, what it can read.
2. **Port.** If it takes data from outside, declare what it needs as a protocol beside its rules, in the feature or, when an adapter must see it too, in a small target of its own. Not in `Core`: that belongs to the agents. Views and rules know only the protocol.
3. **Adapter.** A target of its own that knows the app, the system call or the file format. Only this one knows it.
4. **Feature target** `<Name>Feature`, depending on `HubKit`, `HubStyle` and `NotchShell`: a store, a tile, a page, and a factory that returns a `HubModule`. Draw with the parts of `HubStyle`; what two modules need belongs there.
5. **Wiring in `App`:** a file that puts the concrete parts together, as `ClaudeModule.swift` does, and one `Plugin` in `Wiring.swift`, in the place where the module is to stand: its id (the same as the module's, and never changed, for the settings remember it), name, picture, one short line and how to make it. The user can switch it off; then it is ended, and switching it on makes a new one. So nothing may outlive `run`.
6. **Tests**, with `ModuleContract` among them.

## The smallest module

```swift
extension HubModule {
    /// How full the battery is.
    public static func battery(_ store: BatteryStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("battery"), name: "Battery", changes: changes,
            run: { await store.follow() },                       // feeds the store, ends when cancelled
            glance: { store.isLow ? Glance(urgency: .warning, symbol: "battery.25percent", color: Palette.yellow, text: "\(store.percent)",
                                           words: "Battery low", label: "Battery at \(store.percent) percent",
                                           note: .init(id: "low", title: "Battery", state: "Low", color: Palette.yellow)) : nil },
            happenings: { store.isLow ? [Happening("low", .warning, Palette.yellow)] : [] },   // the edge lights up once
            section: ModuleSection(tiles: { store.hasBattery ? [.battery(store)] : [] }) { dismiss in BatteryPage(store: store) }
        )
    }
}

extension ModuleTile {
    static func battery(_ store: BatteryStore) -> ModuleTile {
        ModuleTile(
            id: "battery", width: .half, tint: store.isLow ? .failure : Tint(Palette.green, Palette.mint), opensPage: true,
            label: { "Battery at \(store.percent) percent" }                  // the whole tile for VoiceOver
        ) { dismiss in
            HStack(spacing: 10) {
                Ring(store.share, [Palette.green, Palette.mint]).frame(width: 42, height: 42)
                Text("\(store.percent)%").font(.system(size: 14, weight: .bold, design: .rounded)).figure()
            }
            .padding(12)
            .frame(minHeight: 150, maxHeight: .infinity, alignment: .top)     // as tall as the half beside it
            .accessibilityHidden(true)                                         // the label has said it
        }
    }
}
```

The store calls `changes.tell()` after every change of what the hub can see. Forgetting it is the usual mistake: the view is right and the closed notch is not.

## Which part for what

- **`words` of a glance** say what it is about, in two or three words with the number: "Claude work 100%", "2 to fix". A display without a notch shows them while there is no note, where a symbol with a number would be a riddle. Beside a camera there is room for the symbol and three characters only.
- **`glance`** only for what is worth a look now. A figure that is always there is not: people stop seeing it. `nil` most of the time.
- **`note` and `progress` of a glance** are for the words of the closed notch: `title` is what it is about, of several the most urgent; `state` is one word, at most ten characters, in its `color`, for it is never cut. A progress has a title too, and its percent for a state. The number beside the camera says how many there are. A note that `stays` is for what waits for the user. Any other is told for five seconds and once for its `id`, so an event that can happen again needs another id each time; the hub decides when it is told (`Moments`), also while another module stands at the camera. `progress` only where the end is known.
- **`openNote`** is asked when the words of a note or a progress are clicked, with its `id`. Open that very thing, as a click in the hub does, and say that you did; if you cannot, say so, and the hub opens with your page. The id has to be enough to find it, also when another thing is in front by then. Never answer or allow anything here. Without `openNote` a click leads to the page.
- **`happenings`** are all things that have come to be so and that the user has neither seen nor put away, not only the one in front. For each new one the edge of the notch lights up once. The hub decides what is new (`Novelty`), so tell them for as long as they are so. `what` names the thing and how it stands, the same for as long as it stands so; `time` tells one time from the next: `.began` where it is the beginning, `.moved` where it may still change meanwhile, nothing where nobody knows. The weight is `waiting`, `failure` (went wrong, or it is too late: these two keep a still edge), `warning` or `news`. Work that goes on is none. What is kept of them on disk is a digest.
- **`spoken`** of a happening, and of what wants attention, is what the hub may [say aloud](voice.md) of it. Without one nothing is said.
- **`phone`** beside it is what may be [told on the phone](phone.md) of it while the user is away. The modules of the agents, of code and of envai have one. Another kind of thing needs a sentence of the relay first, for the phone is never sent words of ours.
  - Its sentence is asked for only when it is to be said, so read there what is so now, and do nothing before. What has to be found out first goes into `gather`. Say it in one short sentence, or two, that ends with a full stop: with names and without, and right in both (`SpokenPhrase`).
  - **Never words that somebody else has written:** no title, message, command or path. A name only as a `SpokenName`, which leaves out what could be taken for an order or an answer.
  - The topic says which switch of the settings it has: `needed` only where somebody waits for the user, `failed`, `done`, `news`, or one of your own, named beside your sentences and listed in `VoiceTopic.all` in `App`.
  - `subject` only where a card and a happening tell of the same thing: then it is said once.
  - Put the sentences into a file of their own, `Spoken<Thing>.swift`, and each of them into the table of `SpokenPhrasesTests`.
- **`glow`** is for how something is, not for what has happened: a calm light around the closed notch that never breathes. Yellow or red, never orange, which says that somebody waits. Whatever lasts among the happenings goes before it, and of several modules the first has it.
- **Urgency:** `waiting` when the user must do something, `warning` before something goes wrong, `ongoing` while something runs, `news` when it is over. Never raise it to be seen sooner. A `warning` is yellow, and red when it is too late; its symbol belongs to one module only, for it is all that a closed notch tells.
- **What matters comes first in the open hub too:** tiles of full width go before all others while the glance of their module is `waiting`, and next while it is a `warning`. A line stands below them. Then come the halves (Mac, limits), then the rest. A tile that only stands beside what the glance calls for, such as the list of the other sessions, says `isCalledFor: false` and stays with the rest.
- **`tiles`**, asked again after each `tell()`. None when there is nothing: an app that is not on this Mac leaves no trace, and an open page of it closes. An `id` stays the same for as long as the tile is about the same thing. The hub draws the surface and the hover, and gives the tile its place.
- **Which tile for what:**
  - *half*: one figure or a few that are always there (Mac, limits). It has 150 pt of height and stands beside another half.
  - *full, 50 to 56 pt*: one thing that wants to be dealt with, with a badge and at most one button ("Open"). In its colour of meaning: `.waiting`, `.warning`, `.failure`. Two at most, then one that counts the rest.
  - *full, with rows*: a few of many, at most four and fewer when something above it is urgent, then "3 more". The page has all.
  - A tile answers at a glance. What has to be read belongs on the page.
- **`page`** as tall as it needs, a `VStack(spacing: TileSurface.spacing)` of parts each `.onTile(tint)`. The hub scrolls it, sets its margins, names it by the module and leads back. There is no page behind a page.
- **A click** anywhere on a tile with `opensPage` leads to the page; a button in it does its own thing. A row that does something has `RowButtonStyle`, a small button `PillButtonStyle`.
- **VoiceOver** finds such a tile as a group: first one button for the whole of it, called `label`, then the buttons in it, and only then comes the next tile. So hide from it what is only drawn.
- **`putAway` of a tile:** where the user may well be done with what it tells, as with a red build: they decide when it goes, not the module. The hub gives the tile a cross while the pointer is over it, and VoiceOver the action "Mark as Seen". Nothing moves aside for it: words fade out before it, and what else stands at the trailing edge hides while `yieldsTrailingEdge` is true. The module keeps that in a `PutAway` of its own: what it is about, how it stands and since when. It leaves that out of the glance and the front, and goes on showing it on its page. Whoever has it also gives its section `closed`: whether something put away is still there, and how all of it is taken back. By that the menu of the hub has "Show Closed Items" while there is any, for all modules at once. Not for what waits for an answer, nor for what is over by itself. A row that is one of several on a tile gets the same cross by `putAwayOnHover`, and its words `fadesBeforeButton`: so Sessions puts "Done" away.
- **`attention`** opens the hub by itself. Only when waiting costs the user something, as a permission request does. New mail does not.
- **Work only while it is seen** (a sample each second, a question over the network) goes into `.task` of the tile and of the page: it starts when they are shown and is cancelled when they are gone. From one to the other both are there for a moment, so count who looks, as `LoadStore` does. `run` is for what must be known while it is closed, and for work that may outlast the open hub: then `.task` only asks for it, and `run` does it.
- **The hub can be open on several displays at once**, and each has its own `.task`: they share one piece of work.
- **A glance that can grow old** takes itself back at the right moment; nobody else will.
- **Is there anything to show?** A view that is not shown cannot find out. `tiles` answers from what the store knows; the store looks when `run` starts, and, where that is worth it, at each opening of the hub: `opened` is told to every module, also to one without a tile.
- **Starting a program** of an agent makes a process that the list of sessions leaves out by itself, as long as the hub is its ancestor.
- **A time beside a word** is the time of what the word says. Where the source does not tell it, name what it is ("Updated 5 min. ago") or leave it out.
- **A page that can grow long** makes only the rows in sight (`LazyVStack`) and gives the list its height, as `SessionPage` does: a thousand rows made at once took 10 s, now 0.05 s.
- **`lack`** is for a module that shows nothing because something is not on this Mac, such as a program: one sentence in the settings, in the place of its summary, for as long as it is on. It tells what the module knows already and starts nothing. Without it a switch is on, nothing comes, and nobody knows why.
- **What one module must know of another** comes through a port with a name of its own, joined in `App`: Mac asks "is something at work" (`WorkSource`) and never hears of agents. When the other module is off, the port says that nobody can tell.
- **What a module does to the Mac** ends with its `run`, and shows for as long as it is so: nothing may go on that the user cannot see and stop.
- **A failure** of the module itself is a quiet line on its tile, never a glance.

## The planned modules, held against the interface

| Module | `glance` | Tiles, page | `attention` | While closed | While open |
| --- | --- | --- | --- | --- | --- |
| Sessions (built) | Waiting, working, finished and not yet seen | One for each that waits, one with rows; all of them | Permission request | Session files | - |
| Limits (built) | `warning` from 90% | Half with rings; every window | - | One wait, until a known reset | Asked if older than 5 min |
| Mac load, [Keep Mac Awake](keep-awake.md) (built) | `warning` when it chokes | Half with the last minute; dials, culprits, the choice to stay awake | - | The system's notices, also of power, a look at the load every 30 s, the use of the processor every 2 s | A sample every 2 s |
| [Code](code-hosts.md) (built) | `warning` while something of mine needs fixing, `news` for reviews asked | One full line, the most urgent; all in groups | - | Asked every 5 min, each minute while a build of mine runs | Asked every minute |
| [envai](envai.md) (built) | `warning` when something was moved away, `waiting` while a start is held back | One full line; all of it with the reasons | Something was moved to quarantine; an agent waits to start | The change of its folder | - |
| [Connect](connect.md) (built) | `news` until the hub was opened once | One full line with a button; what it does and changes | - | One look at the start | - |
| Mail | `news`, with the number | Rows; the latest few | - | The source's notices | - |
| Music, timer | `ongoing` | Full, with buttons | - | The source's notices | - |
| Shelf | - | Rows of files | - | - | - |

Two things these will ask of the frame that it does not have, to be built when the first of them needs it: dropping a file onto the closed notch (shelf), and a picture in place of the symbol (music).

## Before it is handed over

- [ ] Nothing outside its own targets changed, but `Package.swift` and the wiring in `App`.
- [ ] `ModuleContract.breaches` is empty in each of its states, and `endsWhenCancelled`.
- [ ] `Contrast.least` is at least `Contrast.enough` for each colour of words on each of its tints.
- [ ] Without its app or its permission it is not there, and nothing complains.
- [ ] No repeating timer while the hub is closed, unless its document says why and what it costs. One wait for a known moment is fine. What it costs is measured and written in its document.
- [ ] Nothing private in `label` or `announcement`, in logs or on disk. No word of somebody else in `spoken`, but for a `SpokenName`, and none in `phone`: it takes a folder or the path of a project, and the name of a session, and gives away a `PhoneName` and a `SessionName` alone.
- [ ] VoiceOver, Reduce Motion and Increase Contrast; the rules of [design.md](design.md).

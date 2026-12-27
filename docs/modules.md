# Modules: how to add one

For whoever builds the next module, a person or an agent. The why is in [architecture.md](architecture.md), "The frame".

**The rule:** a new module changes nothing in `NotchShell`, `HubKit` or another module. If it cannot be done without that, stop: the interface lacks something. Mend the interface first, for all modules, in a change of its own.

## Steps

1. **Write down what it shows** in `docs/<name>.md`: in the closed notch, in the open one, when it is empty, what it costs, what it can read.
2. **Port.** If it takes data from outside, declare what it needs as a protocol beside its rules, in the feature or, when an adapter must see it too, in a small target of its own. Not in `Core`: that belongs to the agents. Views and rules know only the protocol.
3. **Adapter.** A target of its own that knows the app, the system call or the file format. Only this one knows it.
4. **Feature target** `<Name>Feature`, depending on `HubKit` and `NotchShell`: a store, a view, and a factory that returns a `HubModule`.
5. **Wiring in `App`:** a file that puts the concrete parts together, as `ClaudeModule.swift` does, and one line in `AppDelegate`, in the place where the module is to stand.
6. **Tests**, with `ModuleContract` among them.

## The smallest module

```swift
extension HubModule {
    /// How full the battery is.
    public static func battery(_ store: BatteryStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("battery"), name: "Battery", changes: changes,
            run: { await store.follow() },                       // feeds the store, ends when cancelled
            glance: { store.isLow ? Glance(urgency: .warning, symbol: "battery.25percent", color: .red,
                                           text: "\(store.percent)", label: "Battery at \(store.percent) percent") : nil },
            section: ModuleSection(isEmpty: { !store.hasBattery }) { dismiss in BatteryView(store: store) }
        )
    }
}
```

The store calls `changes.tell()` after every change of what the hub can see. Forgetting it is the usual mistake: the view is right and the closed notch is not.

## Which part for what

- **`glance`** only for what is worth a look now. A figure that is always there is not: people stop seeing it. `nil` most of the time.
- **Urgency:** `waiting` when the user must do something, `warning` before something goes wrong, `ongoing` while something runs, `news` when it is over. Never raise it to be seen sooner. A `warning` is yellow, and red when it is too late; its symbol belongs to one module only, for it is all that a closed notch tells.
- **`section`** as tall as it needs. The hub scrolls and writes the heading. A row that does something has `RowButtonStyle`. Empty when there is nothing: an app that is not on this Mac leaves no trace.
- **`attention`** opens the hub by itself. Only when waiting costs the user something, as a permission request does. New mail does not.
- **Work only while it is seen** (a sample each second, a question over the network) goes into `.task` of the section's view: it starts when the hub opens and is cancelled when it closes. `run` is for what must be known while it is closed, and for work that may outlast the open hub: then `.task` only asks for it, and `run` does it.
- **The hub can be open on several displays at once**, and each has its own `.task`: they share one piece of work.
- **A glance that can grow old** takes itself back at the right moment; nobody else will.
- **Is there anything to show?** A view that is not shown cannot find out. `isEmpty` answers from what the store knows; the store looks when `run` starts.
- **Starting a program** of an agent makes a process that the list of sessions leaves out by itself, as long as the hub is its ancestor.
- **A failure** is a quiet line in its own section, never a glance.

## The planned modules, held against the interface

| Module | `glance` | `section` | `attention` | While closed | While open |
| --- | --- | --- | --- | --- | --- |
| Sessions (built) | Waiting, working, finished | List | Permission request | Session files | - |
| Limits (built) | `warning` from 90% | A line for each agent | - | One wait, until a known reset | Asked if older than 5 min |
| Mac load (built) | `warning` when it chokes | Figures and culprits | - | The system's notices, a look at the load every 30 s | A sample each second |
| Mail | `news`, with the number | The latest few | - | The source's notices | - |
| Music, timer | `ongoing` | Buttons | - | The source's notices | - |
| Shelf | - | Files | - | - | - |

Two things these will ask of the frame that it does not have, to be built when the first of them needs it: dropping a file onto the closed notch (shelf), and a picture in place of the symbol (music).

## Before it is handed over

- [ ] Nothing outside its own targets changed, but `Package.swift` and the wiring in `App`.
- [ ] `ModuleContract.breaches` is empty in each of its states, and `endsWhenCancelled`.
- [ ] Without its app or its permission it is not there, and nothing complains.
- [ ] No repeating timer while the hub is closed, unless its document says why and what it costs. One wait for a known moment is fine. What it costs is measured and written in its document.
- [ ] Nothing private in `label` or `announcement`, in logs or on disk.
- [ ] VoiceOver, Reduce Motion and Increase Contrast; the rules of [design.md](design.md).

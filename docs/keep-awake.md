# Keep Mac Awake

Status: built, a part of the module [Mac](mac-load.md). Asked for by a user of the app, who wanted a button like `caffeinate -ims -w <the hub>`.

An agent works on while nobody touches the Mac, and after some minutes macOS puts the Mac to sleep in the middle of it. A server's session goes on, but the line to it is gone, and with it its requests.

## What it does

At the foot of the page of Mac there is one choice of three:

| Choice | The Mac is kept awake |
| --- | --- |
| Off (usual) | Never: it sleeps as macOS sees fit |
| While Agents Work | While a session works, on this Mac or on a connected server, and for a minute after the last one |
| Always | As long as the hub runs |

- **It holds after a restart** of the hub. The display may go dark in every state.
- **Work** is a session at work, or one whose agent has answered while a command it has started still runs. Sessions that the list leaves out count too. One that waits for the user does not: nobody is there. Nor does one that was [stopped](connect.md#a-turn-that-was-stopped) by an error or a limit, once no command of it runs any more, nor one whose state nobody can tell, or one on a server that is not reached any more.
- **The minute** is there so that nothing comes and goes between two turns. Work that begins is heard at once.
- **On battery below 20% it lets go**, in both states, and says so. It goes on when the Mac is plugged in, or above 25%.
- **Low Power Mode changes nothing.** It is often on for as long as the Mac runs on battery, and it asks macOS to do things more slowly, not to stop them. Who chooses here to stay awake has said the more exact thing, and the limit of 20% guards the battery in any case.
- **Closing the lid still puts the Mac to sleep**, and so does "Sleep" in the Apple menu. The line under the choice says so of the lid. (With a display and power connected macOS lets a closed Mac work on, as it does without the hub.)

What came of the choice stands beside its name: "Awake now", "No agent is at work", "Battery low, paused until plugged in", "Needs Sessions, which is off in Settings", or, should macOS refuse, "macOS does not allow it now".

The tile of Mac has a small cup **only while the Mac is really kept awake**, not merely while something is chosen. VoiceOver says "Kept awake" there. Nothing of it is ever beside the camera: it is what the user has asked for, and no news.

**With the plugin Mac off nothing is held.** Its page is the only place where it can be seen and stopped. The choice is remembered and holds again when the plugin is back.

## How it is built

| Part | Its one job | Must not know |
| --- | --- | --- |
| `AwakeRule` (`KeepAwake`) | From the choice, the power and the work: is the Mac to be kept awake, and why or why not | time as it passes, macOS, agents |
| `AwakeKeeper` (`KeepAwake`) | Hears what changes, asks the rule, takes hold and lets go, waits out the minute | IOKit, agents, views |
| `PowerSource`, `SleepBlocker`, `WorkSource` (`KeepAwake`) | The ports | |
| `MacPowerSource`, `MacSleepBlocker` (`MacPower`) | The power of this Mac, and the request to it | the rule, views |
| `AgentWork` (`App`) | "Is something at work" from the list of the sessions, and what that is called | the rule, power |
| `AwakeTile` (`LoadFeature`) | The choice on the page | where any of it comes from |

- **Mac does not know agents.** It is given a `WorkSource`, which also brings the words: "While Agents Work" is written in `App`.
- **The request** is a power assertion of the app's own, `PreventUserIdleSystemSleep`, the one of `caffeinate -i`. It needs no rights and no other program. It is in force for as long as an object is kept; macOS forgets it when the app ends, also when it crashes or is killed. `pmset -g assertions` shows it as "Notch Hub: an agent is at work" or "Notch Hub: Keep Mac Awake is set to Always".
- **Not taken over from `caffeinate`:** `-s` (`PreventSystemSleep`) is marked in Apple's header as deprecated, not supported and not to be used. `-m` keeps disks spinning, and a Mac of today has none.
- **`AwakeKeeper.follow` is the only time in which anything is held.** `HubModule.load` runs it with the module, so all ends with the plugin.
- **A refusal is no hold.** It is tried again with the next news of power, work or choice.
- **Until the power is known nothing is held**, which is a moment after the start.
- `RunningSessions` keeps the store of the sessions weakly, and nobody is told when that goes. So `AgentWork` asks the settings whether the plugin is on, and tells `nil` ("nobody could tell") when it is off.

## Performance and security

- No polling. macOS tells of power by `notify(3)`, the sessions by the list that is there anyway. The one timer is the minute after the last work. A notice of power costs one look at the power sources.
- Off costs the same as any other state: the notices are heard, and nothing is held.
- The cost is the battery's: a Mac that does not sleep draws power. Hence "Off" at first, the limit of 20%, and the cup.
- Nothing is asked of the user, no setting of the Mac is changed, nothing is read but the state of the power. The reason given to macOS can be read by every program on this Mac, so it names no session and no project.

## Known gaps

- A command left running after an agent's answer, such as a server for development, counts as work for as long as it runs. The cup shows it, and the choice ends it.
- A real change from the mains to the battery, and a real low battery, were tried with made-up readings only.
- On a display with less than about 700 points of height (the largest text a MacBook offers) the page of Mac has to be scrolled now; with the line about a choking Mac on it, below about 765.

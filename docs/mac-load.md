# Mac load

Status: built, a module by [modules.md](modules.md).

A small gauge of the Mac in the notch: how hard it works, how hot it is, and **who is to blame**. Tools with graphs exist; the culprit by name is what they do not have.

## What is shown

- **Tile, half as wide as the hub:** the use of the processor, large, with its last minute as a wave over the same grid as on the page, the temperature, and the heaviest job: "swift-test, 2.4 cores". While the Mac chokes the tile is yellow, or red when it is hot, and says why in place of its name: "Mac is overloaded", "Mac memory low", "Mac memory full", "Mac is too hot". When memory is short the job at its foot is the one that has the most of it: "node, 7.1 GB".
- **Page:** four dials (processor, heat, memory, power of the whole Mac), the last minute with its peak, a second row of dials (each kind of core with its frequency, graphics with its power, the fan as a share of the most it can), the three heaviest jobs with a bar each, and at the end [the choice to keep the Mac awake](keep-awake.md), whose sign on the tile is a small cup.
- **A ring glows when its figure is unusual** (`LoadLevel`), at once, and its symbol takes the same colour:

  | | yellow | orange | red |
  | --- | --- | --- | --- |
  | Processor | from 70% | from 85% | from 95% |
  | Heat | from 90° | from 97° | from 103°, or macOS slows the Mac down |
  | Memory | macOS is short of it (pressure level 2) | | it begins to end programs (level 4) |

  Power never glows: many watts are nothing bad. How much memory is in use says little, so only macOS's own word counts. These steps are a first guess of 2026-12-30, to be set by eye. A ring that is as usual has a cool colour, so heat is no longer orange at 74°. VoiceOver says "raised", "high" or "very high" after the figure.
- **What a full ring is:** all cores, 100 °C, all memory. For power there is no figure for the most a chip can draw: the ring is full at 2.5 W for each core, as measured on an M5, and stays full beyond.
- **A job is counted in cores**, 1.0 is one in full use. Its bar is compared with the heaviest one. A hammer marks a job in a project, a window an app, the apple what remains.
- **The last minute is there when the hub opens.** How busy the processor is, and nothing else, is read every two seconds all the time (`UseSource`): 0.08 ms, 0.004% of a core. It does not run at the low priority of the other figures, or it would come too late when every core is busy. While somebody looks, the full sample gives the points, so that all on the page changes at one moment. Only the first minute after the start of the hub, and a sleep, leave a gap.
- **The closed notch glows** calmly and breathes slowly, without a symbol or a word, when the processor has been at 70% for 20 seconds (yellow) or at 95% (red), and when the strain below is told; 20 calm seconds later it stops (`LevelGauge`, on the mean of three figures, so that a build may take breath). There is no orange: in the notch that says that somebody waits for the user, and whatever waits or has failed goes before this glow. It has a switch of its own in Settings, General ("Glow While the Mac Works Hard"), and is off with the other light. Heat that slows the Mac and memory that is all gone also count as failures, so their red follows the first switch.
- **Closed notch, symbol:** nothing while the Mac is fine. A yellow symbol, red for heat and for memory that is all gone, when it has been choking for 20 seconds, gone after 20 calm ones. The symbol tells the reason, and the tile and the page say it in words, the page with a line on what it means: heat (macOS reports `serious` or `critical`), memory (it reports pressure), work (2.5 or more jobs for each core, by the load average). It never opens the notch, and stands below a waiting session.
- **Who has the memory** is said on a card at the head of the page when memory is short: the job with the most, its project and how much, counted as Activity Monitor does (`ri_phys_footprint`), with all that belongs to the job. For a Mac that is hot or has too much to do the busiest are in the list below anyway. It comes with the call that asks a process for its time, so it costs no call more; only the user's own programs are seen.
- **There are figures at once when the hub opens:** what was measured last stands until the next figures are there, which takes about a second. How busy the processor is, is fresh in any case. The Mac is measured once when the hub starts, for the first look; else only while somebody looks. The last figures are kept in memory only.
- **"–"** stands for a figure that has never been told yet. A figure this Mac does not tell is left out: its dial is not there and the others share the room. When it tells none at all, tile and page say so in one line.
- Nothing is stopped from here, only shown.

### What a job is

A process with all it started. An app is one job with its helpers, also those macOS runs for it, as for the pages of Safari. In a terminal, and for an agent, one command is one job: what stands first in its session and is neither a shell nor a mere starter of something else.

- **It is called by the app only when it is the app** or lies where an app keeps its helpers (`Contents/MacOS`, `Frameworks`, `Helpers`, `XPCServices`, `PlugIns`, `Extensions`, `Library`). Everything else inside an app is a tool with a name of its own: `swift-build` and `git` in Xcode, `rg` in an editor, `docker` in Docker. They run also while the app does not. Simulator, which lies in Xcode, is an app itself.
- **"macOS and others"** is what remains of the processor's time: the system, other users, and what was too short-lived to be seen. The kernel does not tell an ordinary app how busy those are, and to name the heaviest of the rest instead would blame the wrong one. On the Mac of 2026-12-27 it was half a core at rest: `mds`, `WindowServer`, `kernel_task`.
- **The project** is the nearest folder upwards with a `.git`. Desktop, Documents, Downloads, the other folders macOS guards, and other disks are not looked into, since macOS would ask the user; a project there is not named.
- The figures of two seconds are averaged, so that the list does not jump. So a job that has ended fades for some seconds, and the last second of its work is its parent's.

## Where the figures come from

Tried on a MacBook Pro 14" with M5 and macOS 27.3, without administrator rights:

| Figure | Source | Public |
| --- | --- | --- |
| Use of the processor, load, memory | `host_processor_info`, `getloadavg`, `host_statistics64` | Yes |
| Processes | `sysctl`, `proc_pid_rusage`, `proc_pidpath` | Yes |
| Whose helper a process is | `responsibility_get_pid_responsible_for_pid` | **No** |
| Memory pressure, heat state | `DispatchSource`, `ProcessInfo.thermalState`: both report changes themselves | Yes |
| Power of the chip's parts, use of graphics, states of the cores | `libIOReport` | **No** |
| Frequencies of these states | The registry (`pmgr`); the list with as many entries as there are states | Not documented |
| Temperature, fan, power of the whole Mac | `AppleSMC` | **No** |
| Temperature, where the controller has no sensors we know | IOKit's HID sensors | **No** |

The private functions are looked up at run time. One that is missing takes its figure away and nothing else.

- **Temperature** is that of the hottest core: of the sensors `Tp..` (fast cores) and `Te..` (efficient ones) of the controller. It was compared with Mx Power Gadget at 11 moments, at rest and under load, from 60 to 102 °C: the two agree to within 1.5 °C. The 82 against 98 °C of the first try came from the HID sensors, which lie elsewhere on the chip and are cooler. On a chip without `Tp..` (an M3 is said to have other names) their hottest is shown, and is called "Hottest sensor".
- **The dial shows what the whole Mac draws**, by the controller. That of the chip (processor, graphics and neural engine, as `powermetrics` adds it up) is shown only on a Mac whose controller does not tell, and is then called "Chip power".
- **The chip's own counters need somebody with the rights of an administrator.** On macOS 27.3 the counters of processor and neural engine stood still for minutes, until `powermetrics` ran as root; those of graphics went on. Mx Power Gadget has a helper with such rights for it. We do not want one. So a counter that has stood still for five seconds takes its line away, and comes back with it. The controller has keys that rise with the processor. The likeliest, `PHPC`, was compared with the chip's counter while Mx Power Gadget kept that awake (29 intervals, 9 to 22 W, 0 to 9 busy threads): it tells about a quarter more, lags by a second or two, and the two agree only roughly (correlation 0.89). So it is not shown as the power of the processor.
- **Counters of energy stand still while nobody reads them.** The first value can be hours old, and the change to the second is then hundreds of watts. Each value carries the time at which the chip wrote it, and the power goes by those times. Units differ between channels (mJ for the processor, nJ for graphics) and are read, not assumed.
- **A child that ends passes all its time on to its parent**, also what was counted already, so that is taken off again.

## Performance

Measured in the real shell on the display, release build, in percent of one core:

| | Processor | Memory |
| --- | --- | --- |
| Closed | 0.00 to 0.01%, as without the module | about 10 MB more than an empty hub |
| Open | about 1.4% | another 12 MB, on the page 27 MB |
| of that, sampling | 0.3 to 1.0% | |
| Open, the displays asleep | 0.01%, no sampling | |

- **Nothing moves between two samples.** The wave, the dials and the digits did at first, for half of each second, and the app had to draw each frame itself. On an awake display the open hub was seen at about half a core that way.
- So an open hub leaves its overview out while the displays sleep, so that nothing is drawn for nobody.
- **Opening and closing** take about 0.32 s and 0.24 s of the processor with this module alone, nearly all of it SwiftUI's work for the frames of the animation (2026-12-28, M5, one display with a notch). Nothing of the surface is painted by the processor while it grows: a line with a gradient was, each frame then waited for it, and that took 0.37 s and 0.30 s (`SurfaceBackground.rim`, held by `SurfaceBackgroundTests`). **Measure this in a program with `NSApplication.run()`:** in the test runner nothing holds the frames back, the animation takes all of a core, and the figure is about three times too high. Memory rises to about 100 MB for that moment. It was 360 MB while the glass had the hub's own path for a shape: see `NotchShape.body`.
- **What the chip can be asked is found once** (`Kept`): to look for it took 0.1 s of the processor at each opening, all the rest of the instruments takes 7 ms. If fewer channels answer later than did at first, they are found anew.
- The sampling runs at a low priority, so on the slow cores: a sample takes 6 to 7 ms there, more than half of it for the processes. The spread comes from their clock.
- **Open:** one sample every two seconds from the `.task` of the tile or the page, whichever is seen, shared by all displays; going from one to the other does not interrupt it. The second one comes after 0.3 s. When the last viewer is gone, or the displays sleep, all is let go.
- **Closed:** the use of the processor for the last minute, as told above; the glow is fed by the same figure and has no timer; for the rest the notices of the system are awaited: heat, memory, waking, an app that starts or comes to the front. At each the signs are looked at once, and again by itself: every 10 seconds while something suggests work (heat above nominal, short memory, or a load from half of the cores up), else every 30, since macOS sends no notice when a load grows and agents building in the background are just that case. A look is three system calls, not a sample. The load is an average of the last minute, so the symbol follows a jump by about a minute.

## Security

- Names of processes are shown, never their arguments, which may hold secrets. They are not even read.
- Nothing is written to disk or to a log, nothing leaves the Mac. Beside the camera and to VoiceOver by itself only the reason is told, never a name.
- Only reading: no command goes to the controller but those that ask for a value.

## Its place

| Target | Its one job | Must not know |
| --- | --- | --- |
| `LoadCore` | What can be told of a load, when a Mac chokes, the ports `LoadSource` and `StrainSource` | macOS, views |
| `MacLoad` | Read this Mac. One `Instrument` for each source; a new figure is a new instrument | views, the hub |
| `LoadFeature` | Store, tile, page and `HubModule.load`; the choice of [Keep Mac Awake](keep-awake.md) on them | where figures come from |

`LoadCore` is a target of its own and not a part of `Core`: nobody else uses it, `Core` changes when the rules of answering change, and in the feature it would make the adapter depend on views. There are two ports since they have two users: the tile and the page want figures each second, the closed notch wants to be left alone.

A job is not linked to a session of the agents: that would tie two modules together. The folder's name is enough.

## Tests

`swift test --filter "LoadCoreTests|MacLoadTests|LoadFeatureTests"`. Not checks, but tools:

- `NOTCH_PICTURES=<folder>` or, on the real display with glass, `NOTCH_DEMO=<folder>`, with `--filter LoadPictures`: a still of each state.
- `LOAD_LIVE=<seconds> swift test --filter Live`: this Mac's figures, and what each instrument costs.
- `LOAD_COST=<seconds> swift test -c release -Xswiftc -enable-testing --filter Cost`: the table above.

## Not tried

Any chip but the M5: names of cores on Pro and Max, two dies, a Mac without a fan (tested with made-up readings only). A Mac that really runs out of memory or gets too hot. A real sleep.

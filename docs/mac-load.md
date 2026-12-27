# Mac load

Status: design, a module by [modules.md](modules.md), after version 1.

A small gauge of the Mac in the notch: how hard it works, how hot it is, and **who is to blame**. Tools with graphs exist; the culprit by name, beside the agents that started it, is what they do not have.

## What is shown

- **Open notch:** one row of four figures with a short graph of the last minute: power (W), processor (%), temperature (°C), memory. Under it the heaviest jobs by name: "swift test, notch-hub, 240%". A job is a process with all it started, and belongs to a session when that session started it.
- **Closed notch:** nothing while the Mac is fine. A small gauge when it is choking for longer than 20 seconds: the system reports heat, memory pressure, or the load is far above the number of cores. It never opens the notch, and stands below a request and a waiting session.
- A click on the row opens the details: each kind of core, graphics, neural engine, frequency, fan.
- Nothing is stopped from here in the first version: only shown.

## Where the figures come from

Tried on 2026-12-27 on a MacBook Pro 14" with M5 and macOS 27.3, by an ordinary program without administrator rights:

| Figure | Source | Public |
| --- | --- | --- |
| Use of the processor, load, processes | `host_processor_info`, `getloadavg`, `libproc` | Yes |
| Memory pressure, heat state | `DispatchSource` memory pressure, `ProcessInfo.thermalState`: both report changes themselves | Yes |
| Power of processor, graphics, neural engine, memory; use of each core and of graphics | `libIOReport`: one sample cost about 2 ms | **No** |
| Temperature | IOKit's HID sensors: 46 answered; which is which differs from chip to chip | **No** |
| Fan, power of the whole Mac | `AppleSMC` | **No** |

- The private ones are looked up at run time. One that is missing after an update of macOS or on another chip takes its figure away, never the row.
- Units differ between channels (mJ for the processor, nJ for graphics here), so they are read, not assumed.
- Processor figures agree with another tool on the same Mac to within what changes between two moments. Temperatures do not yet: the sensors read 82 °C at the hottest where that tool showed 98, at another moment and by another choice of sensors. To settle before a temperature is shown as "the" temperature.

## Performance and security

- **A gauge of load must not be a load.** Sampled once a second while the row is on the screen. While it is closed only the public signals are awaited, and the load is looked at every 10 seconds while a session works, not at all otherwise.
- Processes are listed only while the row is open. Their names are shown, never their arguments, which may hold secrets.
- Nothing is written to disk and nothing leaves the Mac.

## Its place

`Core` gets a port `LoadSource`; `MacLoad`, a new target, reads the system; `LoadFeature` draws. Nothing in the agents' part changes; the link from a job to a session goes through the process ids the sessions already have.

## Tests

Each source missing; units; a sensor that gives nonsense; a counter that starts anew after sleep; a job with children that end; a Mac without a fan; the gauge appears after 20 seconds and goes without flicker; the hub's own use while open below 1% of a core.

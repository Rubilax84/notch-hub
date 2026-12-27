# What others put in the notch

Looked at on 2026-12-27, from their own pages; prices and figures are what the pages say, nothing was installed. Ideas here are not promises: what is planned stands in [roadmap.md](roadmap.md).

| App | What it has | Price |
| --- | --- | --- |
| [Vibe Island](https://github.com/vibeislandapp/vibe-island) | 25 or more coding agents, permission cards, questions, jump to the terminal, limits, background tasks and ports, SSH | One-time, trial |
| [boring.notch](https://github.com/TheBoredTeam/boring.notch) | Music, calendar, shelf with AirDrop, volume and brightness | Free, open source |
| [NotchThings](https://apps.apple.com/us/app/notchthings/id6762610441) | About twenty small tools: clipboard, notes, timers, mixer, load, agents' usage | $6.99 |
| [NotchDodo](https://www.producthunt.com/p/notchdodo/notchdodo-now-shows-fan-speed-cpu-temp-and-the-app-hogging-your-mac) | Load, temperature, fan, alert for an app that holds a core for five minutes | Not stated |
| [Brow](https://brow-landing.pages.dev/blog/best-macbook-notch-apps-2026) | Screenshots, focus timer, load, music, files, menu bar manager | Free |

By the same Brow page, a competitor's, NotchNook has music, files and calendar for $30, and Alcove music, AirPods and charging for $5.

**Common to most:** music, files, load, calendar. **Rare:** agents with answers. **Not seen in these:** the state of a pull request, of a long build, of a print farm.

**What people complain about:** battery and processor. One user [traced a shorter battery life](https://forums.macrumors.com/threads/notchnook.2463695/) to a notch app. So the budget of each module in [modules.md](modules.md) is a feature.

## Apple itself

macOS 27.3 has Live Activities of Mac apps: in the Dynamic Island where there is one, [in the menu bar on other Macs](https://support.apple.com/en-us/120684). ActivityKit is in the SDK for macOS 27.3. A single status will be there for every app without a hub. What stays ours: several things in one place, the most important one chosen, and an answer given on the spot. A Live Activity may become another way out for the same signal, beside the notch; whether an app outside the App Store may start one has to be tried.

## Music

Since macOS 15.4 the system tells what is playing only to programs with Apple's own right. The known [way round](https://github.com/ungive/mediaremote-adapter) goes through the system's Perl. The open way is to ask Music and Spotify by their scripting interface, with the user's consent, which leaves out browsers.

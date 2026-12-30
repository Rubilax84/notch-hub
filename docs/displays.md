# MacBook displays: notch, island or neither

Collected on 2026-12-27. Models and resolutions are from Apple's specifications. Apple publishes no size of the notch: those figures are measurements, ours or of other developers, linked below.

## Which Mac has what

| Mac | Years | Native pixels | Top of the display |
| --- | --- | --- | --- |
| MacBook Pro 14" | 2021 to 2026, M1 Pro to M6 | 3024 x 1964 | Notch |
| MacBook Pro 16" | 2021 to 2026, M1 Pro to M5 Max | 3456 x 2234 | Notch |
| MacBook Air 13.6" | 2022 to 2026, M2 to M5 | 2560 x 1664 | Notch |
| MacBook Air 15.3" | 2023 to 2026, M2 to M5 | 2880 x 1864 | Notch |
| **MacBook Pro 14" PROLED XDR** (Mac17,11 and 17,13) | November 2026, M5 Pro and Max | 3024 x 1986 | **Dynamic Island** |
| **MacBook Pro 16" PROLED XDR** (Mac17,10 and 17,12) | November 2026, M5 Pro and Max | 3472 x 2266 | **Dynamic Island** |
| MacBook Neo 13" | 2026, A18 Pro | 2408 x 1506 | Neither, the camera is in the bezel |
| MacBook Air M1; MacBook Pro 13" M1 and M2; all with Intel | to 2022 | | Neither |

## Size of the notch

There are two housings. In pixels each stays the same; in points it changes with the "Looks like" setting.

| Housing | In panel pixels | Scale: size in points |
| --- | --- | --- |
| MacBook Pro | about 370 x 64 | 14" at 1512 x 982 (default): **185 x 32**, measured here on Mac17,2. 14" at 1800 x 1169: about 220 x 38. 16" at 1728 x 1117: 185 x 32, reported |
| MacBook Air | 312 x 56 | 15" at 1440 x 932: **156 x 28**; 1710 x 1107: 185 x 33.5; 1920 x 1243: 208 x 37.5; 1280 x 828: 139 x 25; 1024 x 663: 111 x 20. 13" at 1710 x 1112: 209 x 38; 179 x 32 reported for an M4, which fits 1470 x 956 |

Some tables give 220 x 38 for the 16" at 1800 x 1169. That is a scale of the 14", and the numbers fit it, so the 16" there is probably a mistake. Nobody we found has published a full measurement of a 16".

## Dynamic Island

Measured by another developer on Mac17,13 with macOS 27.2: a gap of 59 pt between the two areas beside the camera, `safeAreaInsets.top` 40, a menu bar of 45. macOS draws its own island there, about 60 x 33 pt, a little below the edge, and widens it to about 140 while the microphone is on. It does not appear in screenshots.

So a Mac with an island reports a "notch" too. Treated as one, it gets a black stub over the system's island.

From macOS 27.3, Live Activities of Mac apps also show in the menu bar of Macs without an island.

## What the hub does

- **No table of models in the code.** The size is read from `NSScreen` whenever the displays change, so a new model or another scale needs no update.
- **Notch:** the surface grows out of it, on its real edges: on some Macs it is half a point off the centre. Corners are a share of the notch's height, not fixed points. Heights and positions may be halves of a point.
- **Island** (a gap under 120 pt): the system's island is never covered. The hub's capsule stands below it and opens from there.
- **Neither, or a scale "below the notch":** the capsule, as on an external display.
- **When the capsule is there** is chosen in the settings (`CapsuleRule`): while something goes on, only when the user is needed, always, or never. With nothing to tell it is a plain black one, 56 pt wide, that opens as the notch does. A full screen app hides it in any case.

## A swipe between Spaces

The notch is part of the glass, so the hub must not travel with a desktop. No public setting of a window prevents it: `canJoinAllSpaces` with `stationary` still travels. `ScreenLayer` therefore holds the window in a layer of its own above the Spaces.

- **It is a private interface of macOS** (SkyLight), so the app cannot go to the App Store. Tried on macOS 27.3.
- The functions are looked up at run time. If they are gone after an update, the window behaves as before, and nothing else depends on them.
- The layer is below the login window and the lock screen.
- It costs nothing while nothing changes: one call when the window is shown.

## To do in version 1

Fixtures of every row above in the tests; corners by height; real edges in place of the centre; the island. The island can only be tried on such a Mac: until then it is marked as not tried.

## Later

Live Activities as Apple's own way to stand in the island: worth a look before building more for it.

## Sources

Apple: [Pro models](https://support.apple.com/en-us/108052), [Air models](https://support.apple.com/en-us/102869), [14" PROLED](https://support.apple.com/en-us/148301), [16" PROLED](https://support.apple.com/en-us/148302), [Neo](https://www.apple.com/macbook-neo/specs/). Measurements: [Air 15"](https://github.com/LorcanChinnock/warble/pull/97), [Air 13"](https://github.com/valenvivaldi/notch-fight/pull/1), [Air 13" M4](https://github.com/romardanyan-a11y/cyclop), [island](https://github.com/AGIHunt/blurt/pull/113), [Pro 16"](https://crestnotch.app/macbook-notch-dimensions). [Live Activities on the Mac](https://www.macrumors.com/2026/11/04/macos-27-3-live-activities-in-menu-bar/).

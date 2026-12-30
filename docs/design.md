# Notch Hub: design rules

The app should feel like a part of macOS: solid and native. It is black at the camera and coloured below it. The base is Apple's Human Interface Guidelines, above all Live Activities, since a hub around the camera is the same idea. HIG has no page for a third-party panel in the notch of a Mac, so where it is silent, the nearest rule is named here.

The look is that of `prototype/colour.png` (drawn by `colour.swift`): coloured tiles, chosen by the owner on 2026-12-27. The older clickable prototype shows behaviour only. Its eyes, orange glow, limit line and bouncing do not go into the app.

## Shape and layout

- **Quiet:** exactly the hardware notch, nothing drawn outside it, but for the light when something happens (see Attention).
- **Compact:** one symbol on the left, one number on the right, read as a single piece of information and snug around the camera. Each side is 28 pt wide, the limited width Live Activities ask for. A figure that the strip below says already is not said here too.
- **The strip below the camera**, only while there is something to say; else the notch is as tall as the camera. Words of 12 pt semibold (20 pt high): on the left what it is about, in white, on the right its state as one word in the state's colour ("Checkout tests, Waiting", "Claude work, 90% used"). Under them a line of 3 pt for how far something is (7 pt in all), which has its name and its percent for as long as it goes on. Of several things the most urgent is named, and the number beside the camera says how many. What is too long ends in "…", the state never. Titles of requests are named here too, also on a shared screen: the owner's decision, 2026-12-29. Words stand for five seconds, once for each event, and for as long as somebody waits for the user. Work without a known end has no line: one that only moves would draw the eye and say nothing. It lies over what is under the menu bar, so it is never there without a reason. A capsule has the same words in itself and no strip. While a still edge stands and there are no words, the notch reaches 4 pt below the camera: its housing hides what lies under it, and the edge would be seen at the two ends alone.
- **A click on the words** opens that very thing: the window of the session, in iTerm its tab, the page of the request in the browser, the window of an update, else the page of the module in the hub. A click beside them opens the hub. It never answers or allows anything. Over the words the pointer is a hand and they stay as they are (`PointingHand`: macOS lets only the app in use change the pointer, and a private function of the window server allows it to the hub; if that is gone after an update, the arrow stays), and the hub waits there for 0.9 s in place of 0.14 before it opens by itself, or it would take the place of what is about to be clicked. For VoiceOver it is one element that says what, its state and how many, with both actions.
- **Capsule, on a display without a notch:** no camera takes the room, so the symbol is followed by the same words as on the strip, and once those have been told by the number with its word: "2 to fix". As wide as its words, 11 pt free at both ends, words of 200 pt at most.
- **Expanded:** 460 pt wide and only as tall as its content, as tall as the display has room for, 900 pt at most; only then it scrolls. A page is made to be seen whole. The measures are those of Apple's own Reminders on macOS 27: corners of 16 pt outside, as a window has them, 8 pt on every tile and on what lies on it, margins of 12 pt, 6 pt between tiles; the curve is the system's continuous one.
- **Overview:** first the alerts: who waits, then what is wrong. Below them a thin line in the colour of the first alert that fades to both sides, with the same room above and below, the only separator of the hub. Then the halves with figures, Mac and Limits, then the rest in the order of the modules (chosen by the owner on 2026-12-29). A tile is as wide as the hub or half of it; two halves stand beside each other and are equally tall. A tile names itself, so there are no headings.
- **Page:** what lies behind a tile, one level deep and no deeper. The top row has a chevron and the module's name, as a navigation title has. The chevron leads back, and Escape does when the hub has the keyboard, which it never takes by itself. Whoever opens the hub again begins with the overview.
- **Card of a question or a plan** ([questions.md](questions.md)): the same tile and the same row of buttons. Below the tile the question, a size larger than its options, and each option as a row of the whole width: a button (`WideButtonStyle`) where the click is the answer, and else a radio button or a checkbox with its words. All words begin at the same edge. A plan stands in a box like that of a command, but as a text: 13 pt in the system font, headings semibold, lists that hang, code in the font of commands, and the marks of Markdown in the quiet colour.
- **External display:** the same content in a capsule.
- **Card of a request:** who asks and for what on an orange tile, as a waiting session has, with the whole folder under the title, never shortened; then everything that will run in a box of its own, then the buttons. In a text of several lines each has its number; a row in which a line only goes on has an arrow, and a space at the end of a row is a dot. The box is as tall as its text, up to 360 pt; what goes on below fades out under a "More Below" button.
- **Something asked on another display:** a single dot.

## Material and colour

- The row beside the camera is black, so that it and the housing are one object. Below it the open surface goes over into a very dark blue that covers 94% of the glass behind it: enough for words on a tile to be read over a white wallpaper. Light on the lower edge and a shadow set it off. The closed capsule, which touches no housing, is glass throughout, 75% covered: its small coloured words have to be read over a white wallpaper as well. With Reduce Transparency nothing shines through.
- **A tile is lit in the colour of what it is about**, from its upper left to its lower right (`Tint`), with a thin light edge. Never stronger than 42%.
- **Colour has a meaning first.** Orange waits for you, yellow is about to go wrong, red went wrong or is too late, green is done, blue is news of a program, purple a review. Small words take the light one where there is one (`rose`, `sky`, `lilac`), the light along the edge the full one. A figure that is as usual is never yellow, orange or red. A module's own colour (Mac blue, limits violet, sessions blue) is what is left when none of these is true. So a tile that turns yellow is seen.
- **Colour is never the only sign:** a badge with a symbol, a word or a figure says the same.
- **Words on a tile have a contrast of at least 4.5 to 1**, measured in the tests at the worst place of the tile over a white wallpaper (`Contrast`). Quiet words are `.quiet`, not `.secondary`, which is too faint there. Increase Contrast makes them louder and gives tiles and tracks a clear edge.
- One glass layer, the floating surface itself. No glass on tiles or as decoration; the buttons of a card get theirs from the system.
- All colours are in `Palette`. The colours of an agent, a job or a state are chosen in the module that knows it.

## Type, symbols, controls

- The system font. On tiles its sizes are fixed, as the picture has them: 13 to 14 pt semibold for a name, 11 to 11.5 for the line under it, 12 bold for the name of a tile. macOS does not scale text styles, so nothing is lost by it. A command is in the monospaced system font.
- **One language:** the words are English, and so are those that macOS writes (days, "5 hours", "2 hr. ago"), on a Mac in any language. Digits, separators, 12 or 24 hours and units are those of the user's region and settings. `CFBundleDevelopmentRegion` in `build-app.sh` tells macOS so, and `Locale.current` is right everywhere; no view chooses a locale.
- Figures are rounded, with digits of one width, and change at once, without any movement (`figure`): the hub is no clock, and a figure that moves draws the eye each second. Rings, bars and the wave stand still between two figures too.
- SF Symbols only, no drawn icons or emoji.
- Standard SwiftUI buttons. Titles are verbs and short: "Allow", "Deny", "Leave to Claude", "Keep Planning". All of a card's buttons look alike: a prominent one would seem to be what Return presses. They are drawn as in an active window, since this one never becomes active and its buttons would look switched off. The button that lets a command run is not the default one: Return must not run it.
- The title says what is asked, the command stands under it in full.

## Motion

- Motion explains a change: the surface grows out of the notch and returns into it, its top never leaving the edge of the display.
- One spring drives width, height, corners and the scale of the content, so all of it moves as one body. It can be turned back at any moment and keeps its speed. All curves are in `Motion`.
- The old view dissolves first, the new one appears when there is room for it. Nothing is cut by a moving edge. One card in place of another, or of the list, dissolves in the same way while the surface takes its new height.
- A page takes the place of the overview as one card does of another, and leads back in the same way.
- Rings and bars glide to their next value in 0.4 s. A wave is pushed to the left by each new point, once a second for half a second.
- Symbols and numbers change in place, with the system's own symbol and number transitions. Rows light up under the pointer and give way under a press.
- The window is given its open size, and laid out, before the animation starts. Otherwise the move inside the larger window joins the animation, and the surface flies to the notch from below.
- **The light along the edge** (`Breath`, chosen by the owner on the real notch): two slow breaths in 3.8 s, in which shades of the state's colour (its hue ± 0.055) flow from the middle to both sides, in three layers: a bright line and glows of 9 and 26 pt. As it grows weak it draws back to the edge and does not pale, or it would turn grey over a coloured wallpaper. Wider shades would turn orange into green and say the wrong thing. It is drawn in a window behind the surface, only outside of its form, and takes no clicks.
- Nothing moves for long at the edge of the view: no blinking, bouncing or endless pulse. A waiting request is a still symbol, and the time left is a number that changes once a minute, and once a second only in the last one.
- With Reduce Motion the panel fades, and figures, rings and waves simply change. Reduce Transparency and Increase Contrast are respected too.

## Attention

- The panel opens by itself only for a request that needs an answer, here or, when it is a notice, in Claude. "Done" and "failed" change the compact view and do not open anything.
- It goes before an open page, and leads back to it.
- **The edge of the closed notch lights up once** when something has happened: who waits, what has failed, a warning, what is done, news, a review. In the colour of its state, one light for the most important of several. Afterwards a calm glow in one colour stays, with a thin line at the edge, only for what waits (orange) and what has failed or is too late (red), for as long as that lasts; all else fades away. How something *is* may glow too, without having lit up first (`glow` of a module, as for a Mac that works hard: yellow or red, never orange): it gives way to what waits or has failed. Whom it bothers turns it off in Settings, General ("Light Up When Something Happens"): then neither light, glow nor line is drawn, and the words and symbols say it alone. What happened meanwhile does not light up later.
- **What is done stays in the hub until the user puts it away.** A look at the hub makes it no news: the closed notch says nothing of it any more, and its row stays. The pointer over the row brings up the same cross as on a tile, in the same place; from two on "Clear Done" stands below the last of them, as quiet as the words beside it, its end in line with theirs. It takes away the rows it stands with and no others: in the overview those in sight, on the page all of them. A click on the row opens the session and clears nothing. For VoiceOver "Clear" is an action of the row.
- **A session that was stopped** by an error or a limit says "Stopped" in red with an exclamation mark, on the page with the reason before the time where there is one: "Too many requests", "Billing", "Sign in again". It stands before what is done. In the closed notch its name and "Stopped" stand below the camera, and the red glow stays until the hub was open. It is put away as what is done is; the words below the last row say what they take: "Clear Done", "Clear Stopped" or "Clear Stopped and Done".
- There is no light for work that goes on or for how far it is, for the same thing told again (a refresh, a lost connection, a sleep, another display or Space, a new start of the app), for what the user has put away, while the displays sleep, or while the hub is open or opens. What came while it was open gives none afterwards.
- With Reduce Motion nothing breathes: the still edge comes in that colour for 2.8 s. With Increase Contrast it is twice as wide and at full strength.
- It never takes the keyboard focus from the app in use.
- Everything can be reached with VoiceOver and Full Keyboard Access.
- Settings are an ordinary macOS settings window ([settings.md](settings.md)), with the words macOS itself uses ("Open at Login"). The menu behind "…" and a right click leads there, shows closed items again while there are any, and quits. An optional menu bar item opens a menu, not a popover.

## Check before a screen is accepted

`swift test --filter HubPictures` draws all modules together with invented figures, in each state, and the closed notch and capsule with the words of every module: with `NOTCH_PICTURES=<folder>` offscreen, with `NOTCH_DEMO=<folder>` on the real display over a dark and a light sheet.

Record the real displays while `NOTCH_DEMO=1 swift test --filter Demo` runs, and go through the frames (`NOTCH_DEMO=<folder>` also keeps a still of each state, of the hub's own window only): glass cannot be seen in offscreen pictures (`NOTCH_PICTURES=<folder> swift test --filter Pictures`), and animated scrolling does not run in them.

Light and dark wallpaper, both displays, Reduce Motion, Increase Contrast, VoiceOver, the longest command and the longest session name; a screenshot beside a system panel of macOS.

## Sources

[Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities), [Materials](https://developer.apple.com/design/human-interface-guidelines/materials), [Motion](https://developer.apple.com/design/human-interface-guidelines/motion), [Panels](https://developer.apple.com/design/human-interface-guidelines/panels), [Alerts](https://developer.apple.com/design/human-interface-guidelines/alerts), [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar), read on 2026-12-27.

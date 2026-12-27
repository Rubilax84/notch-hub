# Notch Hub: design rules

The app should feel like a part of macOS: solid, quiet and native. The base is Apple's Human Interface Guidelines, above all Live Activities, since a hub around the camera is the same idea. HIG has no page for a third-party panel in the notch of a Mac, so where it is silent, the nearest rule is named here.

The clickable prototype shows behaviour, not the look. Its eyes, orange glow, limit line and bouncing do not go into the app.

## Shape and layout

- **Quiet:** exactly the hardware notch, nothing drawn outside it.
- **Compact:** one symbol on the left, one number on the right, read as a single piece of information and snug around the camera. Each side is 28 pt wide, the limited width Live Activities ask for.
- **Expanded:** only as tall as its content. Corners and margins are concentric with the outer edge.
- **External display:** the same content in a capsule.
- **Card of a request:** who asks and for what, then everything that will run in a box of its own, then the buttons. The box is as tall as its text, up to 216 pt; what goes on below fades out under a "More Below" button.
- **Something asked on another display:** a single dot.

## Material and colour

- The row beside the camera is black, so that it and the housing are one object. Below it the open surface turns into dark Liquid Glass, with light on the lower edge and a shadow. The capsule, which touches no housing, is glass throughout.
- The glass is one layer, the floating surface itself, as in Control Center. A black layer over it keeps text legible. No glass on rows or as decoration; controls get theirs from the system.
- System colours with their meaning: orange for waiting, red for failed, green for finished. Colour is never the only sign: a symbol or a word goes with it.
- Small amounts of colour on the dark surface.

## Type, symbols, controls

- The system font through text styles, medium weight or heavier in the compact view. A command is in the monospaced system font.
- SF Symbols only, no drawn icons or emoji.
- Standard SwiftUI buttons. Titles are verbs and short: "Allow", "Deny", "Leave to Claude". All of a card's buttons look alike: a prominent one would seem to be what Return presses. They are drawn as in an active window, since this one never becomes active and its buttons would look switched off. The button that lets a command run is not the default one: Return must not run it.
- The title says what is asked, the command stands under it in full.

## Motion

- Motion explains a change: the surface grows out of the notch and returns into it, its top never leaving the edge of the display.
- One spring drives width, height, corners and the scale of the content, so all of it moves as one body. It can be turned back at any moment and keeps its speed. All curves are in `Motion`.
- The old view dissolves first, the new one appears when there is room for it. Nothing is cut by a moving edge. One card in place of another, or of the list, dissolves in the same way while the surface takes its new height.
- Symbols and numbers change in place, with the system's own symbol and number transitions. Rows light up under the pointer and give way under a press.
- The window is given its open size, and laid out, before the animation starts. Otherwise the move inside the larger window joins the animation, and the surface flies to the notch from below.
- Nothing moves for long at the edge of the view: no blinking, bouncing or endless pulse. A waiting request is a still symbol, and the time left is a number that changes once a second.
- With Reduce Motion the panel fades. Reduce Transparency and Increase Contrast are respected too.

## Attention

- The panel opens by itself only for a request that needs an answer, here or, when it is a notice, in Claude. "Finished" and "failed" change the compact view and do not open anything.
- It never takes the keyboard focus from the app in use.
- Everything can be reached with VoiceOver and Full Keyboard Access.
- Settings are an ordinary macOS settings window. An optional menu bar item opens a menu, not a popover.

## Check before a screen is accepted

Record the real displays while `NOTCH_DEMO=1 swift test --filter Demo` runs, and go through the frames (`NOTCH_DEMO=<folder>` also keeps a still of each state, of the hub's own window only): glass cannot be seen in offscreen pictures (`NOTCH_PICTURES=<folder> swift test --filter Pictures`), and animated scrolling does not run in them.

Light and dark wallpaper, both displays, Reduce Motion, Increase Contrast, VoiceOver, the longest command and the longest session name; a screenshot beside a system panel of macOS.

## Sources

[Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities), [Materials](https://developer.apple.com/design/human-interface-guidelines/materials), [Motion](https://developer.apple.com/design/human-interface-guidelines/motion), [Panels](https://developer.apple.com/design/human-interface-guidelines/panels), [Alerts](https://developer.apple.com/design/human-interface-guidelines/alerts), [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar), read on 2026-12-27.

# Notch Hub: design rules

The app should feel like a part of macOS: solid, quiet and native. The base is Apple's Human Interface Guidelines, above all Live Activities, since a hub around the camera is the same idea. HIG has no page for a third-party panel in the notch of a Mac, so where it is silent, the nearest rule is named here.

The clickable prototype shows behaviour, not the look. Its eyes, orange glow, limit line and bouncing do not go into the app.

## Shape and layout

- **Quiet:** exactly the hardware notch, nothing drawn outside it.
- **Compact:** one symbol on the left, one number on the right, read as a single piece of information and snug around the camera. Each side is 28 pt wide, the limited width Live Activities ask for.
- **Expanded:** only as tall as its content. Corners and margins are concentric with the outer edge.
- **External display:** the same content in a capsule.

## Material and colour

- The surface joined to the notch is black, so that it and the camera housing are one object.
- Liquid Glass is for controls only and used sparingly, never behind text or as a decoration of the content. Standard controls get it from the system.
- System colours with their meaning: orange for waiting, red for failed, green for finished. Colour is never the only sign: a symbol or a word goes with it.
- Small amounts of colour on the dark surface.

## Type, symbols, controls

- The system font through text styles, medium weight or heavier in the compact view. A command is in the monospaced system font.
- SF Symbols only, no drawn icons or emoji.
- Standard SwiftUI buttons. Titles of one or two words that are verbs: "Allow", "Deny". The button that lets a command run is not the default one: Return must not run it.
- The title says what is asked, the command stands under it in full.

## Motion

- Motion explains a change: the panel grows out of the notch and returns to it. System springs, short, and always interruptible.
- Nothing moves for long at the edge of the view: no blinking, bouncing or endless pulse. A waiting request is a still symbol.
- With Reduce Motion the panel fades. Reduce Transparency and Increase Contrast are respected too.

## Attention

- The panel opens by itself only for a request that needs an answer. "Finished" and "failed" change the compact view and do not open anything.
- It never takes the keyboard focus from the app in use.
- Everything can be reached with VoiceOver and Full Keyboard Access.
- Settings are an ordinary macOS settings window. An optional menu bar item opens a menu, not a popover.

## Check before a screen is accepted

Light and dark wallpaper, both displays, Reduce Motion, Increase Contrast, VoiceOver, the longest command and the longest session name; a screenshot beside a system panel of macOS.

## Sources

[Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities), [Materials](https://developer.apple.com/design/human-interface-guidelines/materials), [Motion](https://developer.apple.com/design/human-interface-guidelines/motion), [Panels](https://developer.apple.com/design/human-interface-guidelines/panels), [Alerts](https://developer.apple.com/design/human-interface-guidelines/alerts), [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar), read on 2026-12-27.

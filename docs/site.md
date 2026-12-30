# The landing page

`site/` is the page of Notch Hub for the root of `https://notch.layerflow3d.com/`. It is plain HTML, CSS and JavaScript modules: no build, no dependency, nothing from another host.

## What it is for

It is for people who run Claude Code, Codex or Antigravity on a MacBook. They should first download the app, then look at the source.

The notch at the top of the visitor's own window is the product. The page under it is a picture book, eight paintings by Winslow Homer of people who are busy with something else, and the notch calls. What a visitor meets:

| Section | What it says | What the notch does |
| --- | --- | --- |
| First screen | Keep reading. The notch calls you. | An agent works; after 7 seconds it asks for one permission. This is the only thing that opens by itself, once. |
| Asked twice, seen once | The same request in the notch and in a buried terminal | Nothing. Both times are those of this very visit. |
| It calls, you answer | Permission, question, plan | A question waits; three buttons open the three cards. |
| The light says what happened | Orange, red, green, purple | Four small displays, each with a notch in its colour; pressing one lights the real notch. |
| The build broke after you left | Builds and reviews on GitHub and GitLab | A failed build. |
| What your Mac is busy with | Load and limits, two pictures of the app | A limit at 93%. |
| Your Mac may sleep | Keep Mac Awake, in its place: the page Mac of the hub hangs open, dimmed, and only the switch is lit | The switch on the page and the one in the hub are the same. |
| Far away, in the same notch | Servers over ssh | A request from a server. |
| Your own script, too | `notch-hub show --progress` | A slider in a terminal window moves the line in the notch. |
| What it can do for whom, Questions, Download, macOS stops it once | Facts, answers, the file, the steps of `how-to-open.txt` | Goes on with what was left open. |

- Whoever does not touch the notch can read the whole page. Escape, a click elsewhere or reading on folds it up.
- "Asked twice" stands on two displays of a MacBook: the lit notch over what is being read, and the same request behind a window. On a phone only the second is drawn, since the living notch is right above.
- On a phone the page has the top of a MacBook's display with the notch in it, and offers the link instead of the file. The black goes on 200 px above the screen, because a browser inside an app (Telegram's, for one) shows the page behind its see-through address as well. What is fixed is cut off there, so that black is a part of the page and travels with the scrolling (`.above-screen`).
- With less motion the light is a still edge. Without a script the notch is a plain black one in its closed form, and pictures of the app stand where the live parts would be.
- The painting of the first screen runs from edge to edge; the words on and under it, and everything below, keep to a column of 80rem (`--side`). The links stand to the right of the middle, where the notch hangs, and only the light and the download are bands of colour across the page. A painting has square corners, what belongs to the app has round ones (`--round`): art and tool side by side, each in its own form.
- The app is not notarized. The page says so beside the download and gives the steps.

**The notch speaks of what lies right under it,** a line at 18% of the screen, once that has stayed there for 0.28 s (`page/arrival.js`). In "The light says what happened" each word lights its own colour, every time.

**What happens by itself is calm.** The first request opens its card only before a visitor who has stood still at the top of the page for 0.9 s (`page/rest.js`). Whoever reads on is asked by the closed notch alone: nothing opens over what is being read, and no figure is put into a text that is on the screen. A change of the height alone, as the address bar of a phone makes at every scroll, redraws nothing.

**The words of a section come in as one,** as soon as their first line is on the screen, and pictures simply stand there (`page/arrival.js`). They came line by line and the pictures behind a cut before: whoever scrolled fast in Safari saw holes and an empty card. Only opacity and place move, which costs the page nothing.

All sessions, folders and figures are invented. The two large pictures in "What your Mac is busy with" are taken from the app itself with such figures.

## How it is built

```
core/    store, clock, one duration in words
hub/     world (what goes on), glance (what the closed notch tells), surface (closed or open, with which page), hub (both)
story/   cast, the first request, what follows an answer, what each section tells, the time of a card
view/    draws hub/ into the notch: parts, tiles, pages, cards, light and edge, shape; touch.js turns pointer and keys into events
page/    parts of the page that are not the hub: the two waits, the slider, the newest version, the fresh page, the link, how sections come in
main.js  joins all of them
```

- `hub/` and `story/` know no DOM and take their clock from outside. `view/` decides nothing. Only `main.js` knows everybody.
- `css/hub.css` is the product: sizes, radii, colours and light of `Sources/NotchShell` and `Sources/HubStyle`, one point to one pixel. When the app changes its look, change it there and in `view/`. One thing is only here: the shade under the closed notch (`.halo::before`), because a page is paper and not a display. `css/base.css` and `css/sections.css` are the page.
- The curves come from `Motion.swift` and `Breath.swift`. The browser gets each move as a whole; nothing runs between two events, and there is no timer that goes on for ever. The time of a card counts only while the card is open.
- No heading stands in the middle 260 px of the page on a desktop, because the notch hangs there.
- Everything visible is text put in as text. There is no markup in strings and no style attribute, so the policy in the page forbids both.

### After a publishing

Nobody has to empty a cache.

- Styles and scripts go up under an address of their own for each content, `v/<digest>/…` (`scripts/release_of_parts.py`), and may be kept for ever. A new page asks for new addresses, so no old style or script can get into it: Safari was seen to hold on to them although they were given with `no-cache`. What went up before stays there for whoever still has the old page.
- The page and the pictures are given with `no-cache`: a browser asks each time and gets an empty answer while they are the same.
- A tab that is open, or that the browser brings back, asks for nothing by itself. So `page/fresh.js` asks for the time of the page (`HEAD`, no body) when it opens and whenever somebody comes back to it, and loads the page anew if the one on the site is newer. The place in the page stays.
- `site/index.html` keeps the plain addresses and works as it lies there. The page on the site differs from it in these addresses and in the list of scripts that are to come at once (`modulepreload`), without which they would come one after another.
- Until the scripts are there, or where they never come, the notch stands in its closed form, black, with its curves and its shade.

### Safety

- The policy (`Content-Security-Policy` in `index.html`) allows only what the page brings along. No cookie, no storage, no tracker, no form.
- The newest version is read from `/mac/appcast.xml`, only on the page's own host. A link is taken only if it is exactly `https://notch.layerflow3d.com/mac/notchHubMac_<version>.dmg`; else the link in the page stands.

## Work on it

```
python3 -m http.server 8741 --bind 127.0.0.1 --directory site    # then http://127.0.0.1:8741/
node --test site/tests/*.test.js
```

To publish, run `python3 scripts/publish_site.py`. It puts everything in `site/` except `tests/` at the root of the host, beside `mac/`, the page last, and compares each file with what the host gives back. It needs the same access as a release: [release.md](release.md). The storage knows no start page, so a rule at Cloudflare for this host alone turns `/` into `/index.html`. With a new version, change the number, the size and the link in `index.html`: they are what a visitor without a script gets.

## For searches

- Title, description, one address (`canonical`), `sitemap.xml` and the data in `index.html` (schema.org: the site and the app, free, for macOS). `site/tests/search.test.js` holds their lengths and that they agree. The version is not in the data, so a release has nothing to change there.
- There is no `robots.txt` in `site/`: Cloudflare writes one for the whole domain, which lets searches in, and would put its own text into ours, so that publishing would find the file changed. The sitemap is given to Google Search Console by hand.

## Pictures

Winslow Homer, public domain, from Wikimedia Commons: The New Novel, The Dinner Horn, Snap the Whip, Eight Bells, The Lookout "All's Well", The Fog Warning, Breezing Up; and Northeaster from the open collection of the Metropolitan Museum. The footer links to each source. `img/og.jpg` is a picture of the page itself.

## Known gaps

- The icons are drawn for the page; the app uses SF Symbols, which may not be put on a site.
- On a computer without the system face of Apple the page uses that system's own.
- The pages of Mac and Limits in the live notch are shorter than those of the app.
- In a narrow landscape phone the open hub scrolls inside itself.

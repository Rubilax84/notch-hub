#!/usr/bin/env python3
"""Draws the pictures above the notices in Telegram: a strip of a painting from the page, and the notch with what has happened in it.

    python3 scripts/phone-pictures.py [folder]

They are kept in relay/public/phone/picture, where the relay gives them to Telegram. Telegram remembers a picture by its address: one that has
been deployed and is changed gets another name, here and in relay/src/picture.ts. Needs Google Chrome.
"""
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
ORANGE, RED, SKY, GREEN = "#FF9F2E", "#FF4B4B", "#8CC4FF", "#32D974"  # of Sources/HubStyle/Palette.swift
WIDTH, HEIGHT, SCALE = 320, 112, 4
ABOVE = 100  # a window is not made as low as the picture, and sips crops around the middle

# name: painting, how near in % (100 is its whole width), which part of it, words in the notch, colour of the dot. No head belongs under the notch.
PICTURES = {
    "waiting": ("dinner-horn-1200", 160, "0% 21%", "Waiting", ORANGE),
    "question": ("fog-warning-1600", 100, "50% 19%", "Question", ORANGE),
    "plan": ("breezing-up-1600", 100, "50% 48%", "Plan ready", SKY),
    "stopped": ("northeaster-1400", 100, "50% 60%", "Stopped", RED),
    "build": ("eight-bells-1100", 100, "50% 27%", "Build failed", RED),
    "review": ("alls-well-1000", 100, "50% 27%", "Review", SKY),
    "start": ("snap-the-whip-1700", 100, "50% 40%", "Start stopped", RED),
    "test": ("new-novel-1880", 100, "50% 50%", "Test", GREEN),
}

PAGE = """<meta charset="utf-8"><style>
html, body {{ margin: 0; overflow: hidden; background: #000 }}
div {{ position: relative; margin-top: {above}px; width: {width}px; height: {height}px; background: url("{painting}") {part} / {near}% auto }}
p {{ position: absolute; top: 0; left: 50%; transform: translateX(-50%); margin: 0; padding: 5px 17px 7px; border-radius: 0 0 14px 14px; background: #000;
  color: #fff; font: 600 14px/1.2 system-ui; white-space: nowrap }}
i {{ display: inline-block; width: 9px; height: 9px; margin-right: 7px; border-radius: 50%; background: {color} }}
</style><div><p><i></i>{words}</p></div>"""


def draw(name, folder):
    painting, near, part, words, color = PICTURES[name]
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as place:
        page, shot = pathlib.Path(place, "page.html"), pathlib.Path(place, "shot.png")
        source = (ROOT / "site/img" / f"{painting}.webp").as_uri()
        page.write_text(PAGE.format(width=WIDTH, height=HEIGHT, above=ABOVE, near=near, part=part, color=color, painting=source, words=words))
        # It does not always end by itself once the picture is written.
        try:
            subprocess.run([CHROME, "--headless=new", f"--user-data-dir={place}/profile", "--allow-file-access-from-files", "--hide-scrollbars",
                            f"--force-device-scale-factor={SCALE}", f"--window-size={WIDTH},{HEIGHT + 2 * ABOVE}", f"--screenshot={shot}", page.as_uri()],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=12)
        except subprocess.TimeoutExpired:
            pass
        subprocess.run(["sips", "--cropToHeightWidth", str(HEIGHT * SCALE), str(WIDTH * SCALE), "-s", "format", "jpeg",
                        "-s", "formatOptions", "82", str(shot), "--out", str(folder / f"{name}.jpg")], check=True, stdout=subprocess.DEVNULL)


if __name__ == "__main__":
    folder = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "relay/public/phone/picture"
    folder.mkdir(parents=True, exist_ok=True)
    for name in PICTURES:
        draw(name, folder)
        print(name)

"""Puts the landing page, `site/` without its tests, at the root of the site the app updates from.

    python3 scripts/publish_site.py

1. all that the page needs goes up and is fetched and compared, 2. only then the page itself, so it never names a file
that is not there. Nothing is deleted, and nothing under `mac/`, where the versions lie, is touched.
"""
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from publish import Site, Storage, arrived

ROOT = Path(__file__).resolve().parent.parent / "site"
PAGE = "index.html"
VERSIONS = "mac"
AT_ONCE = 6
KINDS = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".xml": "application/xml; charset=utf-8",
    ".webp": "image/webp",
    ".jpg": "image/jpeg",
    ".png": "image/png",
}
# The parts keep their names when they change, so a browser has to ask each time; pictures may be a day old.
# Cloudflare would take a mailto: link for an address to hide and rewrite it: "no-transform" forbids that.
FRESH, A_DAY = "no-cache, no-transform", "public, max-age=86400"


def parts(root):
    """What belongs on the site, by its key. A file of an unknown kind stops it: it was hardly meant for everybody."""
    found = {}
    for file in sorted(root.rglob("*")):
        inside = file.relative_to(root)
        if not file.is_file() or inside.parts[0] == "tests" or file.name == ".DS_Store":
            continue
        if file.suffix not in KINDS or file.is_symlink() or inside.parts[0] == VERSIONS:
            sys.exit(f"{inside} does not belong on the site")
        found[inside.as_posix()] = file
    if PAGE not in found:
        sys.exit(f"{root} has no {PAGE}")
    return found


def publish_site(root, storage, site, wait=time.sleep):
    files = parts(root)
    page = files.pop(PAGE)

    def bring(entry):
        key, file = entry
        kind = KINDS[file.suffix]
        storage.put(file, key, A_DAY if kind.startswith("image/") else FRESH, kind)
        return key, arrived(file, key, site, wait)

    with ThreadPoolExecutor(AT_ONCE) as side_by_side:
        missing = [key for key, is_there in side_by_side.map(bring, files.items()) if not is_there]
    if missing:
        sys.exit(f"The site does not give these back whole: {', '.join(missing)}. The page was not touched.")
    if not bring((PAGE, page))[1]:
        sys.exit("The page is up, but the site does not give it back whole.")
    print(f"{len(files) + 1} files are on the site")


if __name__ == "__main__":
    if len(sys.argv) != 1:
        sys.exit(__doc__)
    publish_site(ROOT, Storage(), Site())

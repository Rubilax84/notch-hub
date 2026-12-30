"""Gives the styles and scripts of the page an address of their own for each content, `v/<digest>/…`.

A browser that holds on to an old file cannot mix it into the new page, because the new page never asks for that address.
The page in `site/` keeps its plain addresses, so it works as it lies there.
"""
import hashlib
import re

FOLDERS = ("css/", "js/")
START = '<script type="module" src="js/main.js"></script>'
ADDRESS = re.compile(r'((?:href|src)=")((?:css|js)/)')


def is_versioned(key):
    return key.startswith(FOLDERS)


def folder_for(files):
    """`files` maps a key to its bytes. The same content always has the same folder."""
    digest = hashlib.sha256()
    for key in sorted(filter(is_versioned, files)):
        for part in (key.encode(), files[key]):
            digest.update(len(part).to_bytes(8, "big") + part)
    return f"v/{digest.hexdigest()[:12]}/"


def page_for(page, keys, folder):
    """The page with those addresses. It names every script, so they come at once and not one after another."""
    if page.count(START) != 1:
        raise ValueError(f"The page has to start its script once, with {START}")
    scripts = sorted(key for key in keys if key.startswith("js/") and key != "js/main.js")
    ahead = "".join(f'<link rel="modulepreload" href="{key}">\n' for key in scripts)
    return ADDRESS.sub(rf"\g<1>{folder}\g<2>", page.replace(START, ahead + START))

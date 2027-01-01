"""Looks whether the model of the voice lies where every app will ask for it: docs/release.md, step 3.

    python3 scripts/voice_on_site.py <address of the folder>

It asks as the app does (Sources/VoiceModel/ModelDownload.swift): no redirection, a 200, the very size. The whole file is fetched and its SHA-256
compared where the last version given out had another model; that version was held against the same file before. Nothing is changed or kept.
"""
import hashlib
import re
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

KNOWN_BY = "Sources/VoiceModel/ModelFile.swift"
ROOT = Path(__file__).parent.parent


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_):
        return None


class Web:
    """What a person's app gets."""

    def ask(self, method, address):
        """The answer, to be read and closed. A refusal is an error."""
        request = urllib.request.Request(address, method=method, headers={"User-Agent": "Notch Hub release", "Accept-Encoding": "identity"})
        return urllib.request.build_opener(NoRedirect).open(request, timeout=60)


def model(source):
    """Name, size and SHA-256 of the model that the app in this source asks for."""
    found = re.search(r'name: "([^"]+)", size: ([\d_]+), digest: "([0-9a-f]{64})"', source)
    if not found:
        sys.exit(f"{KNOWN_BY} does not say which model it is")
    return found[1], int(found[2]), found[3]


def last_source():
    """The same file in the last version given out, empty where there is none."""
    def git(*command):
        return subprocess.run(["git", "-C", str(ROOT), *command], capture_output=True, text=True)

    tag = git("describe", "--tags", "--abbrev=0", "--match", "v*").stdout.strip()
    return git("show", f"{tag}:{KNOWN_BY}").stdout if tag else ""


def check(folder, source, last, web):
    name, size, digest = model(source)
    if not re.fullmatch(r"https://[^/]+/(.*/)?", folder):
        sys.exit(f"{folder!r} is no folder that an app would ask: https, and with a slash at its end")
    address, is_new = folder + name, digest not in last
    try:
        with web.ask("HEAD", address) as answer:
            told = answer.headers.get("Content-Length")
        if told != str(size):
            sys.exit(f"{address} has {told} bytes, and the app wants {size}. Nobody could turn the voice on.")
        if is_new:
            summed = hashlib.sha256()
            with web.ask("GET", address) as answer:
                while piece := answer.read(1 << 20):
                    summed.update(piece)
            if summed.hexdigest() != digest:
                sys.exit(f"{address} is another file: SHA-256 {summed.hexdigest()}. Nobody could turn the voice on.")
    except (urllib.error.URLError, OSError) as error:
        sys.exit(f"{address}: {error}. Nobody could turn the voice on.")
    print(f"{name} is on the site, {'every byte of it' if is_new else 'as with the last version'}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    check(sys.argv[1], (ROOT / KNOWN_BY).read_text(), last_source(), Web())

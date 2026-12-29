"""Puts a new version on the site the app updates from, in the only safe order.

    python3 scripts/publish.py <disk image> <signed feed>

1. the image goes up, 2. it is fetched from the site and compared, 3. the feed goes up: from now on the apps see the
new version, 4. it is fetched and compared too, 5. of the images there only the newest three stay.
When a step fails the later ones do not happen, so the feed never names a file that is not there.

The key for the storage is in the profile "notch-hub" of the AWS command line, never here: see docs/release.md.
"""
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

SITE = "https://notch.layerflow3d.com"
BUCKET = "notch-hub-updates"
KEPT = 3
INSTALLER = re.compile(r"notchHubMac_(\d+)\.(\d+)\.(\d+)\.dmg")


class Storage:
    """The bucket behind the site, through the AWS command line."""

    def _run(self, *command):
        # Checksums only where they are a must: R2 does not know all the kinds AWS adds by itself.
        plain = {**os.environ, "AWS_REQUEST_CHECKSUM_CALCULATION": "when_required"}
        done = subprocess.run(["aws", "--profile", "notch-hub", *command], capture_output=True, text=True, env=plain)
        if done.returncode:
            sys.exit(f"The storage refused: {done.stderr.strip()}")
        return done.stdout

    def put(self, file, key, cache, kind=None):
        """`kind` is the content type, where the AWS command line cannot be left to guess it."""
        told = ["--content-type", kind] if kind else []
        self._run("s3", "cp", "--only-show-errors", "--cache-control", cache, *told, str(file), f"s3://{BUCKET}/{key}")

    def names(self, folder):
        listed = self._run("s3api", "list-objects-v2", "--bucket", BUCKET, "--prefix", f"{folder}/", "--output", "json")
        return [entry["Key"].removeprefix(f"{folder}/") for entry in json.loads(listed or "{}").get("Contents") or []]

    def delete(self, key):
        self._run("s3", "rm", "--only-show-errors", f"s3://{BUCKET}/{key}")


class Site:
    """What a person's app gets."""

    def read(self, key):
        request = urllib.request.Request(f"{SITE}/{key}", headers={"User-Agent": "Notch Hub release"})
        try:
            with urllib.request.urlopen(request, timeout=60) as answer:
                return answer.read()
        except urllib.error.URLError as error:
            print(f"{key}: {error}")
            return None


def version(name):
    found = INSTALLER.fullmatch(name)
    return tuple(int(part) for part in found.groups()) if found else None


def surplus(names):
    """The installers older than the newest three. What is not an installer of ours is never in here."""
    ours = sorted(filter(version, names), key=version, reverse=True)
    return ours[KEPT:]


def publish(folder, installer, feed, storage, site, wait=time.sleep):
    new = version(installer.name)
    if not new:
        sys.exit(f"{installer.name}: the name has to tell the version")
    if installer.name not in feed.read_text():
        sys.exit(f"{feed.name} does not name {installer.name}")
    there = storage.names(folder)
    if any(version(name) >= new for name in there if version(name)):
        sys.exit(f"{installer.name} is not newer than what is on the site: raise the version")

    # Installers never change under their name; the feed must be fresh at every look.
    for file, cache in ((installer, "public, max-age=31536000, immutable"), (feed, "no-cache")):
        storage.put(file, f"{folder}/{file.name}", cache)
        if not arrived(file, f"{folder}/{file.name}", site, wait):
            sys.exit(f"{file.name} is up, but the site does not give it back whole. Nothing more was done.")
        print(f"{file.name} is on the site")
    for name in surplus([*there, installer.name]):
        storage.delete(f"{folder}/{name}")
        print(f"{name} deleted")


def arrived(file, key, site, wait):
    for pause in (0, 2, 5, 10):
        wait(pause)
        if site.read(key) == file.read_bytes():
            return True
    return False


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    publish("mac", Path(sys.argv[1]), Path(sys.argv[2]), Storage(), Site())

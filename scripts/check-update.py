"""Proves on a built app what an update does: which ones are installed and which are refused.

    swift build --product UpdateProbe && python3 scripts/check-update.py <Notch Hub.app> [case ...]

Every case has a copy of the app with its real Info.plist and Sparkle, but with a site on this computer, a key made for
the check and a small program in place of the hub, so nothing here touches the real key or the hub that runs.
"""
import base64
import functools
import http.server
import os
import plistlib
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

NAME = "Notch Hub.app"
PROBE = Path(".build/out/Products/Debug/UpdateProbe").resolve()
TOOLS = Path(".build/artifacts/sparkle/Sparkle/bin").resolve()
OLD, NEW = "2.0.0", "2.0.1"
# Runs until it is asked to quit, as the hub does, and leaves a file that names its version.
STAND_IN = """
#import <AppKit/AppKit.h>
int main(void) {
    NSBundle *app = NSBundle.mainBundle;
    NSString *file = [@"started-" stringByAppendingString:[app objectForInfoDictionaryKey:@"CFBundleVersion"]];
    NSURL *place = [app.bundleURL.URLByDeletingLastPathComponent URLByAppendingPathComponent:file];
    [@(getpid()).stringValue writeToURL:place atomically:YES encoding:NSUTF8StringEncoding error:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ exit(0); });
    [NSApplication.sharedApplication run];
}
"""


def run(*command, **more):
    return subprocess.run([str(part) for part in command], check=True, capture_output=True, text=True, **more).stdout


def new_key(folder, name):
    """A key of Sparkle's kind: the file has the 32 secret bytes; returned is the public half for Info.plist."""
    pem = folder / f"{name}.pem"
    run("openssl", "genpkey", "-algorithm", "ed25519", "-out", pem)
    halves = [
        subprocess.run(["openssl", "pkey", "-in", pem, "-outform", "DER", *kind], check=True, capture_output=True).stdout[-32:]
        for kind in ([], ["-pubout"])
    ]
    (folder / name).write_bytes(base64.b64encode(halves[0]))
    return base64.b64encode(halves[1]).decode()


def is_running(process):
    try:
        os.kill(process, 0)
        return True
    except ProcessLookupError:
        return False


class Case:
    def __init__(self, built, root, name, port, public):
        self.built = built
        self.name, self.folder, self.site = name, root / name, root / "site" / name
        self.root, self.identifier = root, f"local.notch-hub.check-{name}"
        self.public, self.url = public, f"http://127.0.0.1:{port}/{name}/"
        self.app = self.folder / NAME
        self.site.mkdir(parents=True)
        self.make(self.folder, OLD)

    def make(self, folder, version):
        folder.mkdir(parents=True)
        app = folder / NAME
        shutil.copytree(self.built, app, symlinks=True)
        shutil.copy(self.root / "stand-in", app / "Contents/MacOS/NotchHub")
        info = app / "Contents/Info.plist"
        values = plistlib.loads(info.read_bytes())
        values |= {
            "CFBundleIdentifier": self.identifier, "CFBundleVersion": version, "CFBundleShortVersionString": version,
            "SUFeedURL": self.url + "appcast.xml", "SUPublicEDKey": self.public,
        }
        info.write_bytes(plistlib.dumps(values))
        run("codesign", "--force", "--options", "runtime", "--entitlements", "scripts/hub-without-team.entitlements", "--sign", "-", app)
        return folder

    def publish(self, version, key="key"):
        source = self.make(self.folder / "source", version)
        self.image = self.site / f"notchHubMac_{version}.dmg"
        run("hdiutil", "create", "-quiet", "-volname", self.name, "-format", "ULFO", "-srcfolder", source, self.image)
        run(TOOLS / "generate_appcast", "--ed-key-file", self.root / key, "--download-url-prefix", self.url, self.site)
        self.feed = self.site / "appcast.xml"

    def update(self):
        done = subprocess.run([PROBE, self.app], capture_output=True, text=True, timeout=50)
        return done.stdout.strip() or done.stderr.strip()[-200:]

    def version(self):
        run("codesign", "--verify", "--strict", "--deep", self.app)
        return plistlib.loads((self.app / "Contents/Info.plist").read_bytes())["CFBundleVersion"]

    def process(self, version):
        """The app of this version, once it runs; nothing after ten seconds without it."""
        note = self.folder / f"started-{version}"
        for _ in range(100):
            if note.exists():
                return int(note.read_text())
            time.sleep(0.1)
        return None

    def clean(self):
        for version in (OLD, NEW):
            note = self.folder / f"started-{version}"
            if note.exists() and is_running(pid := int(note.read_text())):
                os.kill(pid, signal.SIGTERM)
        subprocess.run(["defaults", "delete", self.identifier], capture_output=True)
        (Path.home() / "Library/Preferences" / f"{self.identifier}.plist").unlink(missing_ok=True)
        shutil.rmtree(Path.home() / "Library/Caches" / self.identifier, ignore_errors=True)


def spoil_image(case):
    data = bytearray(case.image.read_bytes())
    data[len(data) // 2] ^= 0xFF
    case.image.write_bytes(data)


def edit_feed(case):
    case.feed.write_text(case.feed.read_text().replace(NEW, "9.9.9"))


def unsign_feed(case):
    text = case.feed.read_text()
    start = text.index("<!-- sparkle-signatures")
    case.feed.write_text(text[:start])


CASES = {
    # name: (version on the site, key, what happens to the site, how it has to end)
    # The number is Sparkle's: a refusal for another reason would prove nothing.
    "newer": (NEW, "key", None, "installed"),
    "same": (OLD, "key", None, "nothing newer"),
    "older": ("1.9.9", "key", None, "nothing newer"),
    "spoiled-image": (NEW, "key", spoil_image, "refused: 4005"),
    "other-key": (NEW, "other", None, "refused: 1000"),
    "edited-feed": (NEW, "key", edit_feed, "refused: 1000"),
    "unsigned-feed": (NEW, "key", unsign_feed, "refused: 1000"),
    "no-image": (NEW, "key", lambda case: case.image.unlink(), "refused: 2001"),
    "no-feed": (NEW, "key", lambda case: case.feed.unlink(), "refused: 2001"),
}


def check(built, root, port, public, name):
    version, key, harm, wanted = CASES[name]
    case = Case(built, root, name, port, public)
    try:
        case.publish(version, key)
        if harm:
            harm(case)
        run("open", "-g", case.app)
        before = case.process(OLD)
        ended = case.update()
        problems = [] if ended.startswith(wanted) else [f"ended with: {ended}"]
        expected = NEW if wanted == "installed" else OLD
        if (found := case.version()) != expected:
            problems.append(f"version {found} is there, not {expected}")
        if is_running(before) != (wanted != "installed"):
            problems.append("the old version " + ("was quit" if wanted != "installed" else "still runs"))
        if wanted == "installed" and not case.process(NEW):
            problems.append("the new version was not started")
        print(f"{'FAILED' if problems else 'ok':7}{name}: {'; '.join(problems) or ended}")
        return not problems
    finally:
        case.clean()


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    built, names = Path(sys.argv[1]).resolve(), sys.argv[2:] or list(CASES)
    with tempfile.TemporaryDirectory(prefix="hub-update-") as folder:
        root = Path(folder).resolve()
        (root / "site").mkdir()
        run("clang", "-x", "objective-c", "-", "-framework", "AppKit", "-o", root / "stand-in", input=STAND_IN)
        public = new_key(root, "key")
        new_key(root, "other")
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=root / "site"))
        threading.Thread(target=server.serve_forever, daemon=True).start()
        with ThreadPoolExecutor(3) as pool:
            passed = list(pool.map(functools.partial(check, built, root, server.server_port, public), names))
        server.shutdown()
    sys.exit(0 if all(passed) else 1)


if __name__ == "__main__":
    main()

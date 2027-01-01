"""python3 scripts/test_voice_on_site.py"""
import contextlib
import hashlib
import io
import sys
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import voice_on_site

FILE = bytes(range(256)) * 10
FOLDER = "https://a.test/voice/"


def source(content=FILE, size=None):
    return f'ModelFile(\n  name: "m.onnx", size: {size or "2_560"}, digest: "{hashlib.sha256(content).hexdigest()}"\n)'


class Server:
    """A real one on this Mac, asked in the place of the address. `log` is what it was asked."""

    def __init__(self, content=FILE, status=200, length=None):
        self.log = log = []

        class Handler(BaseHTTPRequestHandler):
            def answer(self, has_body):
                log.append((self.command, self.path))
                self.send_response(status if self.path.startswith("/voice/") else 200)
                if status == 302:
                    self.send_header("Location", "/elsewhere")
                if length != "none":
                    self.send_header("Content-Length", str(length or len(content)))
                self.end_headers()
                if has_body:
                    self.wfile.write(content)

            def do_HEAD(self):
                self.answer(False)

            def do_GET(self):
                self.answer(True)

            def log_message(self, *_):
                pass

        self.server = HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=self.server.serve_forever, args=(0.01,), daemon=True).start()

    def ask(self, method, address):
        return voice_on_site.Web().ask(method, address.replace("https://a.test", f"http://127.0.0.1:{self.server.server_port}"))


class VoiceOnSiteTest(unittest.TestCase):
    def check(self, server, last="", folder=FOLDER, wanted=None):
        self.addCleanup(server.server.server_close)
        self.addCleanup(server.server.shutdown)
        with contextlib.redirect_stdout(io.StringIO()):
            voice_on_site.check(folder, wanted or source(), last, server)

    def refuses(self, server, why, **more):
        with self.assertRaises(SystemExit) as refusal:
            self.check(server, **more)
        self.assertIn(why, str(refusal.exception))

    def test_a_new_model_is_fetched_whole(self):
        for last in ("", source(b"another")):
            server = Server()
            self.check(server, last)
            self.assertEqual(server.log, [("HEAD", "/voice/m.onnx"), ("GET", "/voice/m.onnx")])

    def test_of_the_model_of_the_last_version_only_the_size_is_asked(self):
        server = Server()
        self.check(server, last=source())
        self.assertEqual(server.log, [("HEAD", "/voice/m.onnx")])

    def test_another_size_or_none_is_refused_before_it_is_fetched(self):
        for length, told in ((2559, "2559"), ("none", "None")):
            server = Server(length=length)
            self.refuses(server, f"has {told} bytes", last=source())
            self.assertEqual(len(server.log), 1)

    def test_other_bytes_of_the_same_size_are_refused(self):
        self.refuses(Server(FILE[::-1]), "another file")

    def test_what_the_app_would_not_take_is_refused(self):
        for status in (404, 403, 500, 302):
            server = Server(status=status)
            self.refuses(server, str(status), last=source())
            self.assertEqual(len(server.log), 1, "nobody is followed elsewhere")

    def test_a_site_that_is_not_there_is_refused(self):
        server = Server()
        server.server.server_port = 1
        self.refuses(server, "Nobody could")

    def test_a_folder_that_no_app_would_ask_is_refused(self):
        for folder in ("http://a.test/voice/", "https://a.test/voice", "", "https:///voice/"):
            server = Server()
            self.refuses(server, "no folder", folder=folder)
            self.assertEqual(server.log, [])

    def test_it_knows_the_model_of_this_app(self):
        name, size, digest = voice_on_site.model((voice_on_site.ROOT / voice_on_site.KNOWN_BY).read_text())
        self.assertTrue(name.endswith(".onnx") and size > 100_000_000 and len(digest) == 64)
        with self.assertRaises(SystemExit):
            voice_on_site.model("let kokoro = nobody")


class ReleaseTest(unittest.TestCase):
    def test_it_is_looked_for_before_anything_is_built_or_published(self):
        lines = (voice_on_site.ROOT / "scripts/release.sh").read_text().splitlines()
        places = [next(at for at, line in enumerate(lines) if line.startswith(begin)) for begin in (
            "python3 scripts/voice_on_site.py", "swift test", "image=$(scripts/dmg.sh", "python3 scripts/publish.py")]
        self.assertEqual(places, sorted(places))


if __name__ == "__main__":
    unittest.main()

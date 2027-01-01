"""python3 scripts/test_phone_on_site.py"""
import contextlib
import io
import sys
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import phone_on_site

ADDRESS = "https://phone.a.test"
SCRIPTS = Path(__file__).parent


class Server:
    """A real one on this Mac, asked in the place of the address. `log` is what it was asked."""

    def __init__(self, status=401, cache="no-store"):
        self.log = log = []

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                log.append((self.path, self.headers["Authorization"]))
                self.send_response(status)
                if status == 302:
                    self.send_header("Location", "/elsewhere")
                if cache:
                    self.send_header("Cache-Control", cache)
                self.send_header("Content-Length", "0")
                self.end_headers()

            def log_message(self, *_):
                pass

        self.server = HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=self.server.serve_forever, args=(0.01,), daemon=True).start()

    def ask(self, address, secret):
        return phone_on_site.Web().ask(address.replace(ADDRESS, f"http://127.0.0.1:{self.server.server_port}"), secret)


class PhoneOnSiteTest(unittest.TestCase):
    def check(self, server, address=ADDRESS):
        self.addCleanup(server.server.server_close)
        self.addCleanup(server.server.shutdown)
        with contextlib.redirect_stdout(io.StringIO()):
            phone_on_site.check(address, server)

    def refuses(self, server, why, **more):
        with self.assertRaises(SystemExit) as refusal:
            self.check(server, **more)
        self.assertIn(why, str(refusal.exception))

    def test_it_asks_once_for_a_link_that_nobody_has(self):
        server = Server()
        self.check(server)
        (path, secret), = server.log
        self.assertEqual(path, "/phone/link")
        self.assertRegex(secret, r"^Bearer [A-Za-z0-9_-]{43}$")

    def test_any_other_answer_is_refused(self):
        for status in (200, 302, 403, 404, 500, 503):
            server = Server(status)
            self.refuses(server, str(status))
            self.assertEqual(len(server.log), 1, "nobody is followed elsewhere")

    def test_a_401_of_somebody_else_is_refused(self):
        for cache in (None, "private"):
            self.refuses(Server(cache=cache), "does not answer as the relay")

    def test_a_relay_that_is_not_there_is_refused(self):
        server = Server()
        server.server.server_port = 1
        self.refuses(server, "Nobody could")

    def test_an_address_that_no_app_would_ask_is_refused(self):
        for address in ("http://phone.a.test", "https://phone.a.test/", "https://phone.a.test/phone", "https://", "phone.a.test", "", "https://a@b.test"):
            server = Server()
            self.refuses(server, "no address", address=address)
            self.assertEqual(server.log, [])


class ReleaseTest(unittest.TestCase):
    """What the scripts do with the address, by their own lines."""

    def test_it_is_looked_for_before_anything_is_built_and_only_where_there_is_an_address(self):
        lines = (SCRIPTS / "release.sh").read_text().splitlines()
        places = [next(at for at, line in enumerate(lines) if line.startswith(begin)) for begin in (
            "python3 scripts/test_phone_on_site.py", '[[ -z "$phone" ]] || python3 scripts/phone_on_site.py "$phone"', "swift test", "image=$(scripts/dmg.sh", "python3 scripts/publish.py")]
        self.assertEqual(places, sorted(places))

    def test_a_release_takes_no_address_of_a_trial(self):
        guard = next(line for line in (SCRIPTS / "release.sh").read_text().splitlines() if "keys or places of a rehearsal" in line)
        self.assertIn("${NOTCHHUB_PHONE:-}", guard)

    def test_the_app_gets_it_only_where_there_is_one(self):
        self.assertIn('[ -z "$phone" ] || plutil -insert NotchPhoneRelay -string "$phone"', (SCRIPTS / "build-app.sh").read_text())
        address = next(line for line in (SCRIPTS / "updates.conf").read_text().splitlines() if line.startswith("phone="))[6:]
        self.assertTrue(address == "" or address.startswith("https://"))


if __name__ == "__main__":
    unittest.main()

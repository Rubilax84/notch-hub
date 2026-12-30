import contextlib
import io
import tempfile
import unittest
from pathlib import Path

import publish_site


class Host:
    """Storage and site in one: what was put is what is given back, unless it is spoiled."""

    def __init__(self, *spoiled):
        self.files, self.told, self.spoiled = {}, [], spoiled

    def put(self, file, key, cache, kind=None):
        self.files[key] = file.read_bytes()
        self.told.append((key, cache, kind))

    def read(self, key):
        return b"other" if key in self.spoiled else self.files.get(key)


class PublishSite(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        for name in ("index.html", "js/main.js", "css/hub.css", "img/a.webp", "tests/a.test.js", ".DS_Store"):
            self.add(name)

    def add(self, name):
        file = self.root / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(name)

    def publish(self, host):
        with contextlib.redirect_stdout(io.StringIO()):
            publish_site.publish_site(self.root, host, host, wait=lambda _: None)

    def refuses(self, host):
        with self.assertRaises(SystemExit) as stopped:
            self.publish(host)
        return str(stopped.exception)

    def test_the_page_goes_last_and_tests_stay_at_home(self):
        host = Host()
        self.publish(host)
        self.assertEqual(host.files.keys(), {"index.html", "js/main.js", "css/hub.css", "img/a.webp"})
        self.assertEqual(host.told[-1], ("index.html", "no-cache, no-transform", "text/html; charset=utf-8"))

    def test_only_pictures_are_kept_by_browsers(self):
        host = Host()
        self.publish(host)
        told = {key: rest for key, *rest in host.told}
        self.assertEqual(told["img/a.webp"], ["no-cache, no-transform", "image/webp"])
        self.assertEqual(told["js/main.js"], ["no-cache, no-transform", "text/javascript; charset=utf-8"])
        self.assertEqual(told["css/hub.css"], ["no-cache, no-transform", "text/css; charset=utf-8"])

    def test_the_page_waits_for_all_its_parts(self):
        host = Host("js/main.js")
        self.assertIn("js/main.js", self.refuses(host))
        self.assertNotIn("index.html", host.files)

    def test_a_spoiled_page_is_told(self):
        self.assertIn("The page is up", self.refuses(Host("index.html")))

    def test_nothing_goes_up_with_a_stranger_among_the_files(self):
        for name in ("notes.txt", "mac/a.png"):
            with self.subTest(name):
                self.add(name)
                host = Host()
                self.assertIn(name, self.refuses(host))
                self.assertEqual(host.told, [])
                (self.root / name).unlink()

    def test_a_link_to_another_file_is_a_stranger(self):
        (self.root / "img/b.png").symlink_to(self.root / "img/a.webp")
        self.assertIn("img/b.png", self.refuses(Host()))

    def test_no_page_no_upload(self):
        (self.root / "index.html").unlink()
        host = Host()
        self.assertIn("index.html", self.refuses(host))
        self.assertEqual(host.told, [])


if __name__ == "__main__":
    unittest.main()

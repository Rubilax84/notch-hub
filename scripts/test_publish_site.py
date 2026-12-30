import contextlib
import io
import tempfile
import unittest
from pathlib import Path

import publish_site
import release_of_parts

PAGE = '<link rel="stylesheet" href="css/hub.css">\n<img src="img/a.webp">\n' + release_of_parts.START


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
        (self.root / "index.html").write_text(PAGE)
        self.folder = release_of_parts.folder_for({"js/main.js": b"js/main.js", "css/hub.css": b"css/hub.css"})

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
        self.assertEqual(host.files.keys(), {"index.html", self.folder + "js/main.js", self.folder + "css/hub.css", "img/a.webp"})
        self.assertEqual(host.told[-1], ("index.html", "no-cache, no-transform", "text/html; charset=utf-8"))

    def test_what_has_its_own_address_is_kept_and_the_rest_is_asked_for(self):
        host = Host()
        self.publish(host)
        told = {key: rest for key, *rest in host.told}
        self.assertEqual(told["img/a.webp"], ["no-cache, no-transform", "image/webp"])
        self.assertEqual(told[self.folder + "js/main.js"], ["public, max-age=31536000, immutable, no-transform", "text/javascript; charset=utf-8"])
        self.assertEqual(told[self.folder + "css/hub.css"], ["public, max-age=31536000, immutable, no-transform", "text/css; charset=utf-8"])

    def test_the_page_waits_for_all_its_parts(self):
        host = Host(self.folder + "js/main.js")
        self.assertIn("js/main.js", self.refuses(host))
        self.assertNotIn("index.html", host.files)

    def test_the_page_that_goes_up_names_only_what_went_up(self):
        self.add("js/view/a.js")
        host = Host()
        self.publish(host)
        page = host.files["index.html"].decode()
        folder = next(key for key in host.files if key.endswith("js/main.js"))[: -len("js/main.js")]
        self.assertEqual(page, f'<link rel="stylesheet" href="{folder}css/hub.css">\n<img src="img/a.webp">\n'
                         f'<link rel="modulepreload" href="{folder}js/view/a.js">\n<script type="module" src="{folder}js/main.js"></script>')
        self.assertEqual((self.root / "index.html").read_text(), PAGE)

    def test_a_page_without_its_script_stops_all(self):
        (self.root / "index.html").write_text("nothing")
        host = Host()
        self.assertIn("start its script", self.refuses(host))
        self.assertEqual(host.told, [])

    def test_the_address_follows_the_content_and_nothing_else(self):
        of = release_of_parts.folder_for
        first = of({"js/a.js": b"1", "css/b.css": b"2"})
        self.assertRegex(first, r"^v/[0-9a-f]{12}/$")
        self.assertEqual(first, of({"css/b.css": b"2", "js/a.js": b"1", "img/c.webp": b"3"}))
        self.assertEqual(len({first, of({"js/a.js": b"9", "css/b.css": b"2"}), of({"js/x.js": b"1", "css/b.css": b"2"})}), 3)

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

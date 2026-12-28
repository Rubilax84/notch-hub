"""python3 scripts/test_publish.py"""
import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import publish


class Bucket:
    """Storage and site in one; `lost` is how many looks do not find what was put there."""

    def __init__(self, *names, lost=0, spoiled=()):
        self.files, self.log, self.lost, self.spoiled = {f"mac/{name}": b"" for name in names}, [], lost, spoiled

    def put(self, file, key, cache):
        self.log.append(("put", key, cache))
        self.files[key] = file.read_bytes()

    def names(self, folder):
        return [key.removeprefix(f"{folder}/") for key in self.files if key.startswith(f"{folder}/")]

    def delete(self, key):
        self.log.append(("delete", key))
        del self.files[key]

    def read(self, key):
        if self.lost:
            self.lost -= 1
            return None
        return b"other" if key in self.spoiled else self.files.get(key)


def dmg(number):
    return f"notchHubMac_{number}.dmg"


class PublishTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def publish(self, bucket, number="1.10.0", name=None, feed=None):
        installer = self.folder / (name or dmg(number))
        installer.write_bytes(b"app")
        appcast = self.folder / "appcast.xml"
        appcast.write_text(feed or f"<url>{installer.name}</url>")
        with contextlib.redirect_stdout(io.StringIO()):
            publish.publish("mac", installer, appcast, bucket, bucket, wait=lambda _: None)

    def refuses(self, bucket, **more):
        with self.assertRaises(SystemExit):
            self.publish(bucket, **more)

    def test_installer_goes_before_feed_and_surplus_goes_last(self):
        bucket = Bucket(dmg("1.2.0"), dmg("1.9.0"), dmg("1.3.0"))
        self.publish(bucket)
        self.assertEqual([entry[:2] for entry in bucket.log], [
            ("put", f"mac/{dmg('1.10.0')}"), ("put", "mac/appcast.xml"), ("delete", f"mac/{dmg('1.2.0')}")])

    def test_only_the_feed_is_asked_for_anew_every_time(self):
        bucket = Bucket()
        self.publish(bucket)
        self.assertEqual([entry[2] for entry in bucket.log], ["public, max-age=31536000, immutable", "no-cache"])

    def test_foreign_files_stay(self):
        bucket = Bucket("notes.txt", "notchHubMac_old.dmg", dmg("1.0.0"), dmg("1.1.0"), dmg("1.2.0"))
        self.publish(bucket)
        self.assertLessEqual({"mac/notes.txt", "mac/notchHubMac_old.dmg"}, bucket.files.keys())
        self.assertNotIn(f"mac/{dmg('1.0.0')}", bucket.files)

    def test_three_versions_delete_nothing(self):
        bucket = Bucket(dmg("1.1.0"), dmg("1.2.0"))
        self.publish(bucket)
        self.assertEqual(len(bucket.files), 4)

    def test_installer_that_does_not_come_back_stops_before_the_feed(self):
        bucket = Bucket(*map(dmg, ("1.1.0", "1.2.0", "1.3.0")), spoiled=[f"mac/{dmg('1.10.0')}"])
        self.refuses(bucket)
        self.assertEqual([entry[1] for entry in bucket.log], [f"mac/{dmg('1.10.0')}"])

    def test_feed_that_does_not_come_back_deletes_nothing(self):
        bucket = Bucket(*map(dmg, ("1.1.0", "1.2.0", "1.3.0")), spoiled=["mac/appcast.xml"])
        self.refuses(bucket)
        self.assertEqual({entry[0] for entry in bucket.log}, {"put"})

    def test_slow_site_is_waited_for(self):
        bucket = Bucket(lost=3)
        self.publish(bucket)
        self.assertIn("mac/appcast.xml", bucket.files)

    def test_same_or_older_version_is_refused(self):
        for there in ("1.10.0", "1.11.0"):
            bucket = Bucket(dmg(there))
            self.refuses(bucket)
            self.assertEqual(bucket.log, [])

    def test_wrong_name_and_foreign_feed_are_refused(self):
        for more in ({"name": "notchHubMac.dmg"}, {"feed": "<url>notchHubMac_1.9.0.dmg</url>"}):
            bucket = Bucket()
            self.refuses(bucket, **more)
            self.assertEqual(bucket.log, [])


if __name__ == "__main__":
    unittest.main()

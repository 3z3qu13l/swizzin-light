"""Tests of sources/python/swizlogin.py: python3 -m unittest discover -s tests/python"""

import base64
import importlib.util
import io
import sys
import unittest
from pathlib import Path
from unittest import mock

SOURCE = Path(__file__).resolve().parents[2] / "sources" / "python" / "swizlogin.py"
spec = importlib.util.spec_from_file_location("swizlogin", SOURCE)
assert spec and spec.loader
swizlogin = importlib.util.module_from_spec(spec)
spec.loader.exec_module(swizlogin)


class HashTest(unittest.TestCase):
    def test_like_qbittorrent(self) -> None:
        """What qBittorrent 5.3.2 wrote in its settings for this password, set in its own page."""
        salt = "8IAIs7NZW5C61V57yVlH9Q=="
        key = "lxKlz9zH7P2a8eH4RUJbbWYdAzqvO215033pmokWiISsu+dr/GAXPKF9+cO9O1wIEDedSKvHtH0g5N1zRAd6cQ=="
        self.assertEqual(swizlogin.qbittorrent_hash(b"swizzin-test-1", base64.b64decode(salt)), f"{salt}:{key}")

    def test_random_salt(self) -> None:
        self.assertNotEqual(swizlogin.qbittorrent_hash(b"p4ss"), swizlogin.qbittorrent_hash(b"p4ss"))


class MainTest(unittest.TestCase):
    def run_main(self, argv: list[str], stdin: bytes = b"") -> str:
        out = io.StringIO()
        with (
            mock.patch.object(sys, "stdin", io.TextIOWrapper(io.BytesIO(stdin))),
            mock.patch.object(sys, "stdout", out),
        ):
            swizlogin.main(argv)
        return out.getvalue()

    def test_hash_from_stdin(self) -> None:
        self.assertRegex(self.run_main(["qbittorrent"], b"p4ss"), r"^[A-Za-z0-9+/=]{24}:[A-Za-z0-9+/=]{88}\n$")

    def test_usage(self) -> None:
        for argv in ([], ["nope"], ["qbittorrent", "x"]):
            with self.assertRaises(SystemExit) as e:
                self.run_main(argv)
            self.assertIn("usage", str(e.exception.code))


if __name__ == "__main__":
    unittest.main()

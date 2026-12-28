"""Tests of sources/python/swizconf.py: python3 -m unittest discover -s tests/python"""

import importlib.util
import unittest
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[2] / "sources" / "python" / "swizconf.py"
spec = importlib.util.spec_from_file_location("swizconf", SOURCE)
assert spec and spec.loader
swizconf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(swizconf)

XML_KEPT = """<?xml version="1.0"?>
<NetworkConfiguration>
  <BaseUrl>/jellyfin</BaseUrl>
  <LocalNetworkAddresses>
    <string>127.0.0.1</string>
  </LocalNetworkAddresses>
  <KnownProxies>
    <string>10.0.0.1</string>
  </KnownProxies>
</NetworkConfiguration>
"""
XML_NEW = """<NetworkConfiguration>
  <BaseUrl />
  <EnableHttps>true</EnableHttps>
  <LocalNetworkAddresses />
</NetworkConfiguration>"""


class MergeTest(unittest.TestCase):
    def test_nested_key(self) -> None:
        new = "server:\n  port: 5\n  address: 127.0.0.1"
        self.assertEqual(
            swizconf.merge("server:\n  port: 1\n  address: 0.0.0.0\nkomga:\n  x: 1", new, ["port", "address"]),
            "server:\n  port: 5\n  address: 127.0.0.1\nkomga:\n  x: 1",
        )
        with self.assertRaises(ValueError):
            swizconf.merge("komga:\n  x: 1", new, ["port"])

    def test_ambiguous_keys(self) -> None:
        yaml = "server:\n  port: 5"
        for kept, new, key in (
            ("server:\n  port: 1\nother:\n  port: 2", yaml, "port"),
            ("server:\n  Port: 1", yaml, "port"),
            ("management:\n  server:\n    port: 1\nserver:\n  port: 2", yaml, "port"),
            ("server:\n    port: 1", yaml, "port"),
        ):
            with self.subTest(kept=kept), self.assertRaises(ValueError):
                swizconf.merge(kept, new, [key])

    def test_xml(self) -> None:
        out = swizconf.merge(XML_KEPT, XML_NEW, ["BaseUrl", "EnableHttps", "LocalNetworkAddresses"])
        self.assertIn("<BaseUrl />", out)
        self.assertIn("<EnableHttps>true</EnableHttps>", out)
        self.assertNotIn("127.0.0.1", out)
        self.assertIn("<string>10.0.0.1</string>", out)
        self.assertTrue(out.startswith("<?xml") and out.endswith("</NetworkConfiguration>"))

    def test_xml_cut_short(self) -> None:
        with self.assertRaises(ValueError):
            swizconf.merge("<Config>\n  <Port>1</Port>", "<Config>\n  <Port>2</Port>\n</Config>", ["Port"])


if __name__ == "__main__":
    unittest.main()

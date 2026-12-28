#!/usr/bin/env python3
"""Puts the settings swizzin imposes back into a config file an app kept from an earlier install, everything else left
as it is.

Usage: swizconf.py <key>... reads the kept file on stdin and swizzin's fresh one in the SWIZ_TEMPLATE environment
variable, and prints the kept file where each <key> is as in the template. Two formats, told apart by the template's
first character: XML, one element per key under the root, added when missing, deleted when the template has none; else
YAML, the line "key: value", replaced where it is. Exits 1, printing nothing, when a key has no place in the kept file,
or one that cannot be told for sure (missing, written twice, in another case or at another depth in YAML). Standard
library only.
"""

import os
import re
import sys


def _indent(line: str) -> int:
    return len(line) - len(line.lstrip())


def merge_lines(kept: str, template: str, keys: list[str]) -> str:
    old = kept.splitlines()
    for key in keys:
        name = rf"\s*{re.escape(key)}\s*:"
        line = next(line for line in template.splitlines() if re.match(name, line))
        same = [i for i, text in enumerate(old) if re.match(name, text, re.I)]
        if len(same) != 1 or not re.match(name, old[same[0]]) or _indent(old[same[0]]) != _indent(line):
            raise ValueError(f"{key} is not where swizzin writes it in the kept file")
        old[same[0]] = line
    return "\n".join(old)


def merge_xml(kept: str, template: str, keys: list[str]) -> str:
    root = re.search(r"</\w+>\s*\Z", template)
    end = re.search(re.escape(root.group(0).strip()) + r"\s*\Z", kept) if root else None
    if end is None:
        raise ValueError("no closing tag at the end of the kept file")
    body, tail = kept[: end.start()].rstrip(), kept[end.start() :].rstrip()
    for key in keys:
        element = re.compile(rf"\s*<{re.escape(key)}(?:\s*/>|>.*?</{re.escape(key)}>)", re.S)
        body = element.sub("", body)
        if wanted := element.search(template):
            body += "\n  " + wanted.group(0).strip()
    return f"{body}\n{tail}"


def merge(kept: str, template: str, keys: list[str]) -> str:
    return (merge_xml if template.lstrip().startswith("<") else merge_lines)(kept, template, keys)


def main(argv: list[str]) -> None:
    if not argv or not os.environ.get("SWIZ_TEMPLATE"):
        sys.exit("usage: SWIZ_TEMPLATE=<fresh config> swizconf.py <key>... < <kept config>")
    try:
        print(merge(sys.stdin.read(), os.environ["SWIZ_TEMPLATE"], argv))
    except ValueError as error:
        sys.exit(f"swizconf.py: {error}")


if __name__ == "__main__":
    main(sys.argv[1:])

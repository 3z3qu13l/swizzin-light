#!/usr/bin/env python3
"""The password hash qBittorrent keeps, written the way it does.

Run with swizpy (sources/functions/swizpy). Usage: swizlogin.py qbittorrent, the password on stdin, out of the process
list. Prints the hash. Standard library only, Python 3.11 or newer.
"""

import base64
import hashlib
import sys
import uuid


def _b64(data: bytes) -> str:
    return base64.b64encode(data).decode()


def qbittorrent_hash(password: bytes, salt: bytes | None = None) -> str:
    """WebUI\\Password_PBKDF2 of qBittorrent.conf: PBKDF2-HMAC-SHA512, 100000 rounds, 16 byte salt, 64 byte key."""
    salt = uuid.uuid4().bytes if salt is None else salt
    return _b64(salt) + ":" + _b64(hashlib.pbkdf2_hmac("sha512", password, salt, 100000, 64))


def main(argv: list[str]) -> None:
    if argv != ["qbittorrent"]:
        sys.exit("usage: swizlogin.py qbittorrent < password")
    print(qbittorrent_hash(sys.stdin.buffer.read()))


if __name__ == "__main__":
    main(sys.argv[1:])

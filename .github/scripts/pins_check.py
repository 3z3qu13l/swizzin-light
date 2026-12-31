#!/usr/bin/env python3
"""Compares the versions swizzin pins with the newest upstream releases, and checks that the pinned git tags still
point at their recorded commit and that the pinned archives and signing keys still have their sha256. Prints one
Markdown line per finding (nothing when all is current), for the weekly pins-check workflow. Run from the repository
root; GITHUB_TOKEN, when set, raises the GitHub API rate limit."""

import hashlib
import json
import os
import re
import subprocess
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

Version = tuple[int, ...]

# Pins held back on purpose, by finding name: what is newer is printed to the job's log, not to the issue, which
# then closes. Each reason says what lifts the hold
HELD = {
    "Boost": "Boost 1.87 and later removed boost/asio/io_service.hpp, which libtorrent 1.2.20 (RC_1_2, the default "
    "branch) includes: its builds fail until RC_1_2 goes or builds with another Boost",
    "libtorrent-rasterbar": "2.1 links Boost's compiled charconv library, while swizzin uses Boost's headers only: "
    "qBittorrent fails to link against it",
}


def read(path: str) -> str:
    return Path(path).read_text(encoding="utf-8")


def pinned(path: str, name: str) -> str:
    """The value of `name=value` (quotes stripped) in a swizzin file."""
    m = re.search(rf'^\s*{name}="?([^"\s]+)"?', read(path), re.M)
    if not m:
        raise SystemExit(f"{name} not found in {path}")
    return m.group(1)


def table(path: str, name: str) -> dict[str, str]:
    """The ["key"]=value pairs of the `declare -gA name=(...)` table of a swizzin file."""
    m = re.search(rf"declare -gA {name}=\((.*?)\)", read(path), re.S)
    if not m:
        raise SystemExit(f"{name} not found in {path}")
    return dict(re.findall(r'\["([^"]+)"\]=(\S+)', m.group(1)))


def ver(text: str) -> Version:
    return tuple(int(x) for x in re.findall(r"\d+", text))


def http_json(url: str) -> object:
    req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json", "User-Agent": "pins-check"})
    token = os.environ.get("GITHUB_TOKEN")
    if token and url.startswith("https://api.github.com/"):
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.load(resp)


def latest_release(repo: str) -> str:
    data = http_json(f"https://api.github.com/repos/{repo}/releases/latest")
    assert isinstance(data, dict)
    return str(data["tag_name"])


def remote_tags(repo: str) -> dict[str, str]:
    """Tag name to commit, annotated tags dereferenced."""
    out = subprocess.run(
        ["git", "ls-remote", "--tags", f"https://github.com/{repo}.git"],
        check=True,
        capture_output=True,
        text=True,
        timeout=120,
    ).stdout
    tags: dict[str, str] = {}
    for line in out.splitlines():
        sha, ref = line.split("\t")
        name = ref.removeprefix("refs/tags/")
        if name.endswith("^{}"):
            tags[name[:-3]] = sha
        else:
            tags.setdefault(name, sha)
    return tags


def head(url: str) -> str:
    """The last commit of a repository's default branch."""
    out = subprocess.run(["git", "ls-remote", url, "HEAD"], check=True, capture_output=True, text=True, timeout=120)
    return out.stdout.split("\t")[0]


def sha256(url: str) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": "pins-check"})
    digest = hashlib.sha256()
    with urllib.request.urlopen(req, timeout=60) as resp:
        while chunk := resp.read(1 << 20):
            digest.update(chunk)
    return digest.hexdigest()


def archives() -> dict[str, tuple[str, str]]:
    """The archives swizzin downloads at a pinned version, and the signing keys of its apt repositories: their name,
    address and pinned sha256."""
    functions = "sources/functions/"
    qb, rt, github = f"{functions}qbittorrent", f"{functions}rtorrent", "https://github.com"
    rakshasa = pinned(rt, "rtorrent_version")
    boost = pinned(f"{functions}libtorrent", "BOOST_VERSION")
    acme = pinned(f"{functions}letsencrypt", "le_acme_version")
    theme = pinned(f"{functions}fancyindex", "fancyindex_version")
    swizdash = pinned(f"{functions}swizdash", "swizdash_version")
    found = {
        "rTorrent": (f"{github}/rakshasa/rtorrent/archive/refs/tags/v{rakshasa}.tar.gz", pinned(rt, "rtorrent_sha256")),
        "libtorrent (rTorrent)": (
            f"{github}/rakshasa/libtorrent/archive/refs/tags/v{rakshasa}.tar.gz",
            pinned(rt, "libtorrent_rakshasa_sha256"),
        ),
        "qBittorrent": (
            f"{github}/qbittorrent/qBittorrent/archive/release-{pinned(qb, 'qbittorrent_version')}.tar.gz",
            pinned(qb, "qbittorrent_sha256"),
        ),
        "Boost": (
            f"https://archives.boost.io/release/{boost.replace('_', '.')}/source/boost_{boost}.tar.gz",
            pinned(f"{functions}libtorrent", "boost_sha256"),
        ),
        "acme.sh": (
            f"{github}/acmesh-official/acme.sh/archive/refs/tags/{acme}.tar.gz",
            pinned(f"{functions}letsencrypt", "le_acme_sha256"),
        ),
        "fancyindex theme": (
            f"{github}/3z3qu13l/nginx-fancyindex-flat-theme/releases/download/{theme}/nginx-fancyindex-flat-theme.tar.gz",
            pinned(f"{functions}fancyindex", "fancyindex_sha256"),
        ),
        "swizdash": (
            f"{github}/3z3qu13l/swizzin-dashboard/releases/download/v{swizdash}/swizdash.tar.gz",
            pinned(f"{functions}swizdash", "swizdash_sha256"),
        ),
    }
    for name, file, var in (
        ("signing key of Jellyfin", "jellyfin", "jellyfin_key"),
        ("signing key of NodeSource", "npm", "nodesource_key"),
    ):
        path = f"{functions}{file}"
        found[name] = (pinned(path, f"{var}_url"), pinned(path, f"{var}_sha256"))
    for name, repo, var in (
        ("qt6-swizzin", "qt6_crossbuild", "qt_swizzin"),
        ("zlib-ng", "zlib-ng-crossbuild", "zlib_ng"),
    ):
        version = pinned(qb, f"{var}_version")
        url = f"{github}/swizzin/{repo}/releases/download/{version}/debian-bookworm-{name}-amd64.deb"
        found[name] = (url, pinned(qb, f"{var}_sha256"))
    return found


def newest(tags: list[str], pattern: str) -> str | None:
    """The tag matching pattern (its first group is the version) with the highest version."""
    found = [(ver(m.group(1)), m.group(1)) for t in tags if (m := re.fullmatch(pattern, t))]
    return max(found)[1] if found else None


def main() -> int:
    findings: list[str] = []

    def add(name: str, line: str) -> None:
        if name in HELD:
            print(f"held: {line.removeprefix('- ')} ({HELD[name]})", file=sys.stderr)
        else:
            findings.append(line)

    def behind(name: str, have: str, latest: str | None, where: str, url: str) -> None:
        # a lookup that finds nothing, or no plain version, fails the job: read as "current", it would close the issue
        if latest is None or not re.fullmatch(r"\d+(\.\d+)+", latest):
            raise SystemExit(f"{name}: no upstream version found ({latest!r}): the check itself needs fixing")
        if ver(latest) > ver(have):
            add(name, f"- **{name}**: {have} pinned, [{latest}]({url}) available (`{where}`)")

    def series(name: str, pins: list[str], tags: list[str], url: str, where: str) -> None:
        """Each pinned series (major.minor) against its newest tag, and a newer series than the newest pinned."""
        for have in pins:
            prefix = re.escape(".".join(map(str, ver(have)[:2])))
            behind(f"{name} {'.'.join(map(str, ver(have)[:2]))}", have, newest(tags, rf"v({prefix}\.\d+)"), where, url)
        top = newest(tags, r"v(\d+\.\d+\.\d+)")
        if top and ver(top)[:2] > max(ver(have)[:2] for have in pins):
            add(name, f"- **{name}**: a new series, [{top}]({url}), is not offered (`{where}`)")

    qb = "sources/functions/qbittorrent"
    rt = "sources/functions/rtorrent"
    lt = "sources/functions/libtorrent"

    acme = pinned("sources/functions/letsencrypt", "le_acme_version")
    behind(
        "acme.sh",
        acme,
        latest_release("acmesh-official/acme.sh"),
        "le_acme_version",
        "https://github.com/acmesh-official/acme.sh/releases",
    )

    boost = latest_release("boostorg/boost").removeprefix("boost-")
    behind(
        "Boost",
        pinned(lt, "BOOST_VERSION").replace("_", "."),
        boost,
        "BOOST_VERSION",
        "https://github.com/boostorg/boost/releases",
    )

    for name, repo, var in (
        ("qt6-swizzin", "swizzin/qt6_crossbuild", "qt_swizzin_version"),
        ("zlib-ng", "swizzin/zlib-ng-crossbuild", "zlib_ng_version"),
    ):
        behind(name, pinned(qb, var), latest_release(repo), var, f"https://github.com/{repo}/releases")

    behind(
        "swizdash",
        pinned("sources/functions/swizdash", "swizdash_version"),
        latest_release("3z3qu13l/swizzin-dashboard").removeprefix("v"),
        "swizdash_version, swizdash_sha256",
        "https://github.com/3z3qu13l/swizzin-dashboard/releases",
    )

    behind(
        "fancyindex theme",
        pinned("sources/functions/fancyindex", "fancyindex_version"),
        latest_release("3z3qu13l/nginx-fancyindex-flat-theme"),
        "fancyindex_version",
        "https://github.com/3z3qu13l/nginx-fancyindex-flat-theme/releases",
    )

    behind(
        "rTorrent and its libtorrent",
        pinned(rt, "rtorrent_version"),
        newest(list(remote_tags("rakshasa/rtorrent")), r"v(\d+\.\d+\.\d+)"),
        "rtorrent_version, rtorrent_sha256, libtorrent_rakshasa_sha256",
        "https://github.com/rakshasa/rtorrent/releases",
    )
    behind(
        "qBittorrent",
        pinned(qb, "qbittorrent_version"),
        newest(list(remote_tags("qbittorrent/qBittorrent")), r"release-(\d+\.\d+\.\d+)"),
        "qbittorrent_version, qbittorrent_sha256",
        "https://github.com/qbittorrent/qBittorrent/releases",
    )

    lt_tags = remote_tags("arvidn/libtorrent")
    lt_tag = table(lt, "libtorrent_tag")
    lt_commit = table(lt, "libtorrent_commit")
    series(
        "libtorrent-rasterbar",
        [t.removeprefix("v") for t in lt_tag.values()],
        list(lt_tags),
        "https://github.com/arvidn/libtorrent/releases",
        "libtorrent_tag, libtorrent_commit",
    )
    for branch, tag in lt_tag.items():
        if lt_tags.get(tag) != lt_commit[branch]:
            findings.append(
                f"- **libtorrent-rasterbar {tag}**: the tag now points at {lt_tags.get(tag)}, "
                f"not the pinned {lt_commit[branch]}: builds of {branch} are refused"
            )

    node = http_json("https://nodejs.org/dist/index.json")
    assert isinstance(node, list)
    have = int(pinned("sources/functions/npm", "nodesource_major"))
    if (lts := max(ver(release["version"])[0] for release in node if release["lts"])) > have:
        add("Node.js", f"- **Node.js**: {have} pinned, {lts} is the newest LTS (`nodesource_major`)")

    commits = table("sources/functions/rutorrent", "rutorrent_plugin_commit")
    for name, url in table("sources/functions/rutorrent", "rutorrent_plugin_repo").items():
        if (latest := head(url)) != commits[name]:
            add(
                name,
                f"- **{name}**: [{latest[:12]}]({url}/compare/{commits[name]}...{latest}) (`rutorrent_plugin_commit`)",
            )

    pins = archives()
    with ThreadPoolExecutor() as pool:
        sums = dict(zip(pins, pool.map(sha256, [url for url, _ in pins.values()]), strict=True))
    for name, (url, want) in pins.items():
        if sums[name] != want:
            findings.append(f"- **{name}**: [its file]({url}) no longer has the pinned sha256: installs are refused")

    print("\n".join(findings))
    return 0


if __name__ == "__main__":
    sys.exit(main())

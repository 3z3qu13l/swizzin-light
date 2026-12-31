# Contributing

Branch from `master` and target it: `box update` pulls it. Titles and descriptions are in English, in commit format (`fix(rutorrent): …`).

## Before pushing

Commit, then run the CI's own check on every file, and push only when it passes:

```bash
python -m pre_commit run --all-files
python -m unittest discover -s tests/python    # when Python, or a script's helpers, changed
sudo bash tests/bash/run.sh                    # on a test server or any Debian: safe there, see below
```

- pre-commit runs shfmt, shellcheck (every level, following the sourced files), ruff, mypy, the shebang check, `check_units.py` (a unit hides the user's SSH and GPG keys and has a sandbox, or says why not) and `check_apps.py` (an app has the protections of the others, or says why not). It reads the files git tracks: add a new one first.
- Fix the code rather than silence shellcheck. A `# shellcheck disable=SCxxxx` goes on the command, with the reason, for a false positive only.
- `tests/bash` runs the bash functions that carry the security as root, in a mount and a network namespace of its own, on throwaway copies of `/etc` and `/home`. Add a case there with a change to one of them. `test_real_tools.sh` gives the nginx confs, the firewall rules and the units of all the apps to the real nginx, nft and systemd: a new app goes in it. It needs `apt install nginx libnginx-mod-http-fancyindex nftables`.
- `tests/python/test_sourced.py` fails when a script calls a helper without reading its file: bash only says so on the server, and goes on.
- The hooks are pinned by commit: `pre-commit autoupdate --freeze` moves them, then `pre-commit==` in `.github/workflows/lint.yml`. The runner image is fixed too.

## The scripts

`box` finds an app's scripts by its name:

| Script | What it does |
|---|---|
| `scripts/install/<app>.sh` | Installs, checks that the app answers (`app_must_start`), then touches `/install/.<app>.lock` once it does (Let's Encrypt has no lock: its install runs again for each name). Runs again after a failure at any step, and over kept data |
| `scripts/nginx/<app>.sh` | Writes `/etc/nginx/apps/<app>.conf` with `nginx_app_conf`. `box upgrade nginx` runs it again, and `box update` runs it to compare only (`nginx_confs_stale`): it changes nothing but through `nginx_app_conf` and `nginx_rewrite_stopped` |
| `scripts/upgrade/<app>.sh` | Puts the former version back when the new one does not answer (`release_swap`), or says why not on a `# no-rollback:` line. rTorrent and qBittorrent give the command that does it (`build_restart`) |
| `scripts/remove/<app>.sh` | Asks before deleting data (`ask_purge`), undoes all the install did, deletes the lock last. Exits 10 when the admin answers no |
| `scripts/tests/<app>.sh` | `box test`: the unit, the port, the page, and that a request without the login is refused |
| `scripts/update/*.sh` | Run by every `box update`, in name order, on every server: each checks its own lock, never asks, and changes nothing the second time |

Every question has an environment variable that answers it, prefixed with the app's name, listed in `unattended.example.env`.

The rules every script follows (privileges, races, upgrades, protections) are in [.claude/rules/scripts.md](.claude/rules/scripts.md).

## The helpers

`sources/globals.sh` gives every script `color_echo`, `os`, `apt`, `ask`, `files`, `users`, `swizdb` and `swizpy`. A script reads the others itself; `utils` also reads `ports`, `tmp`, `firststart` and `releases`. Each function has its arguments and its effect in the comment above it. The ones to know:

- `apt`: `apt_install`, `apt_remove`, `apt_update`, never raw `apt-get`: they wait for apt's lock and end the script on a failure. `apt_repo_add` for a third-party repository, with the sha256 of its key.
- `ask`: `ask`, `ask_purge`, and `checklist` for a menu with several choices.
- `files`: `write_if_changed` for a config swizzin writes whole, out of the home.
- `users`: `_as_user`, `_rewrite_file`, `_write_user_file`, `_keep_user_conf`, `_set_aside` for anything root reads or writes in the home.
- `utils`: `wait_http`, `unit_sandbox`, `unit_hide_keys`, `while_stopped`, `restart_checked`, `remove_unit`, `apt_remove_stopped`, `remove_app`, `build_prepare` (after `check_swap_on`, for the memory), `root_own_tree`. `units`: `app_unit`; `unit_text` and `unit_write` for a unit that runs as the user, printed by the app's `<app>_unit`, which `box update` compares with the installed one (`unit_update`).
- `releases`: `release_fetch` for every download, which checks it (a sha256, or `digest` for the one GitHub gives); `release_swap`.
- `nginx`: `nginx_app_conf`, `nginx_edit_confs`, `nginx_login_limit`; `include snippets/proxy-app.conf` in a location that proxies to an app.
- `firststart`: `firststart_offline` keeps an app that starts without a login off the network until it has one.
- `localguard`: `local_guard_update`, called by `box` after an install or a removal, and by `nginx_app_setup`, which an install runs before the first start of its app.
- `tmp`: `tmp_cleanup_add` right after each `mktemp`.

Parsing a structured file or computing a hash goes to a module of `sources/python`, with a test in `tests/python`: `swizlogin.py` (qBittorrent's password hash), `swizconf.py` (kept settings), `swizxml.py` (`xml_value`), `swizown.py` (`root_own_tree`). Standard library only, Python 3.11, typed. JSON stays with `jq`.

## Messages

- One line per fact, in the `echo_*` styles of `color_echo`. The output of the tools goes to `$log`.
- A failure says what failed and where to look: `Jellyfin did not start (journalctl -u jellyfin)`.
- An app or file name is printed as text, never as a format.

## Supported releases

The two latest releases of Debian: 12 (bookworm) and 13 (trixie), on amd64. When a new one ships, the oldest goes in the same change: its codename leaves `setup.sh` and `scripts/box` (`_update`), after an `eol-<codename>` tag is pushed for the servers that still run it, with every branch and package that only served it, and the images of the `bash` job of `lint.yml`. In a test on the codename, the old release is the exception and the new one the default.

## Updating pinned build sources

Root builds or runs these, so a new release reaches a server only once it is changed here. The weekly `pins-check` workflow lists those behind upstream in one issue; a pin held back on purpose goes in `HELD` of `.github/scripts/pins_check.py`, with the reason.

- rTorrent (`sources/functions/rtorrent`): `rtorrent_version` and both sha256, `curl -fsSL https://github.com/rakshasa/rtorrent/archive/refs/tags/vX.Y.Z.tar.gz | sha256sum`, then `rakshasa/libtorrent`.
- qBittorrent (`sources/functions/qbittorrent`): `qbittorrent_version` and its sha256 (`https://github.com/qbittorrent/qBittorrent/archive/release-X.Y.Z.tar.gz`). For a new series, read `qt_minimum_version`, `stdcver` and the oldest libtorrent in its build requirements, and what moved in `qBittorrent.conf` or in its login answers (`scripts/tests/qbittorrent.sh`).
- libtorrent-rasterbar and Boost (`sources/functions/libtorrent`): `libtorrent_tag` and `libtorrent_commit` per branch, `BOOST_VERSION` and `boost_sha256`. The keys of the tables stay quoted: shfmt rewrites an unquoted `[a-b]`.
- qt6-swizzin and zlib-ng (`sources/functions/qbittorrent`): for Debian 12 only.
- acme.sh (`sources/functions/letsencrypt`), the fancyindex theme (`sources/functions/fancyindex`), swizdash (`sources/functions/swizdash`): their version and sha256.
- ruTorrent's third-party plugins (`sources/functions/rutorrent`): `rutorrent_plugin_commit`. Read the changes first, and check that swizzin's patch (`sources/patches/rutorrent`) still applies. `box update` installs them again on the servers.
- Node.js (`sources/functions/npm`): `nodesource_major`, the newest LTS.
- The signing keys of the Jellyfin and NodeSource repositories: `jellyfin_key_sha256` (`sources/functions/jellyfin`), `nodesource_key_sha256` (`sources/functions/npm`), and the fingerprint above each. One that changed may be an attack: whoever holds it signs what root installs on every server. Take the new file only once its owner announces the change elsewhere than on the repository's server, even when `gpg --show-keys` names the same key: it leaves out some keys an attacker may have added. A public key server proves nothing: anyone uploads a key there, under any name.

Then the changelog, and a build and `box test` on a VM: Debian 13, and Debian 12 for a change of Qt or zlib-ng.

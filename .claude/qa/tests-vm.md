# VM test grid

What "a fresh install that succeeds" does not show. Pick the families the change touches; the matrix (`docs/test-matrix.md`) has what each app does.

| The change touches… | Families |
|---|---|
| an install, upgrade or remove script | 1, 2, 3 |
| an update script | 1, 3 |
| permissions, ACLs, the home | 2, 4 |
| a login, a password, `box chpasswd` | 3, 4 |
| nginx, a listen address | 3, 4 |

## 1. Releases

- [ ] Debian 13, then Debian 12: older nginx (`listen … http2`), PHP 8.2, Qt 6.4 (qBittorrent installs `qt6-swizzin`).

## 2. Life of the app

- [ ] Install, `box test`, remove with the data kept, install again: the data is back, `box test` passes.
- [ ] Ctrl-C or `kill` halfway through the install or the upgrade, then the command again.
- [ ] `box update` twice: the second one changes nothing.
- [ ] After the removal: no unit in `systemctl --failed`, nothing left in `/etc/nginx`, `/etc/systemd/system`, `/install`.

## 3. Failure paths

- [ ] No network, or a wrong sha256: a clear message, exit 1, the former version still runs.
- [ ] A full disk: no settings file left empty.
- [ ] An app that does not start: the install fails without its lock.

## 4. Access

- [ ] From another machine: only 22, 21, 80, 443, 8444 and the clients' peer ports answer, and one of 32002 to 32101 during an FTP transfer.
- [ ] Without a login: 401 on every protected path, bare path included.
- [ ] As an ordinary account of the server (`useradd`, not `nobody`, a system one): the apps' local ports are refused, after a reboot too.
- [ ] `box chpasswd`: the old password no longer opens anything.

# swizzin-light

A seedbox for one person: a few apps, one user, Debian only. It is a reduced version of [3z3qu13l/swizzin](https://github.com/3z3qu13l/swizzin), itself a fork of [swizzin/swizzin](https://github.com/swizzin/swizzin), under the same license ([GPL-3.0](LICENSE)).

## What it installs

| App | What it is | Address |
|---|---|---|
| nginx | The web server in front of every app. Always installed | |
| rtorrent | BitTorrent client, one version, built on the server | |
| rutorrent | Web interface of rTorrent. Installs ffmpeg | `/rutorrent/`, downloads at `/rtorrent.downloads/` |
| qbittorrent | BitTorrent client, one version, built on the server | `/qbittorrent/`, downloads at `/qbittorrent.downloads/` |
| filebrowserquantum | Files in a browser, and links to share them | `/filebrowserquantum/` |
| jellyfin | Media server. Its admin has your user name and a password of its own, in `/root/.jellyfin.info`. Its other viewers are added in its own dashboard | `/jellyfin/` |
| vsftpd | FTP over TLS | port 21 |
| swizdash | Dashboard of the server and its apps ([swizzin-dashboard](https://github.com/3z3qu13l/swizzin-dashboard)), on Node.js 26 | port 8444 |
| letsencrypt | The certificate of your domain, renewed on its own | |
| ffmpeg | Audio and video tools | |

fail2ban, installed at setup, bans the addresses that guess passwords (SSH, the site, FTP, the FileBrowser Quantum shares).

It runs on Debian 12 (bookworm) and 13 (trixie), on amd64.

## Installation

Log in as root with `su -` or `sudo -i` (not `su` alone, which keeps your user's `PATH`: setup would not find `cracklib-check`), then:

```shell
apt-get -o DPkg::Lock::Timeout=600 update && apt-get -o DPkg::Lock::Timeout=600 install -y git
git clone https://github.com/3z3qu13l/swizzin-light.git /etc/swizzin
bash /etc/swizzin/setup.sh && . ~/.bashrc
```

`setup.sh` asks for your user name, a password and the apps, and installs nginx first. The user it creates is swizzin's only one: they have sudo, and their password opens SSH, the site and the apps, except Jellyfin. After a failure, run it again: it keeps the user it already created. It exits with an error when an app is not installed, or when the `--post-command` fails.

A server that runs swizzin cannot be converted yet: install swizzin-light on a new system.

Without questions, with the password in `BOX_PASSWORD` (`--pass <password>` works too, but every account of the server can read it in the process list):

```bash
BOX_PASSWORD=<password> bash /etc/swizzin/setup.sh --unattend rtorrent rutorrent swizdash --user <name>
```

`--env <file>` reads the answers from a file: see [unattended.example.env](unattended.example.env). `--local` uses the clone it is run from: if `/etc/swizzin` does not exist, setup links the clone's folder there, else it adds `/etc/swizzin/.dev.lock`. Either way, `box update` then leaves the code alone.

## Commands

| Command | What it does |
|---|---|
| `box install <app>...` | Installs apps, nginx first when it is missing |
| `box remove <app>...` | Removes apps. Asks before deleting an app's data; the downloads always stay. nginx goes last, as every app needs it |
| `box upgrade <app>...` | Updates swizzin (as `box update`), then the app. `--all` upgrades every installed app but rtorrent and qbittorrent, long to build, and nginx, whose configs it resets |
| `box update` | Checks out `master` in `/etc/swizzin`, local changes there lost, and runs the update scripts. `--dev`: without git |
| `box test [<app>...]` | Checks that the apps run, answer and refuse a request without a login. `--test` added to `install`, `remove`, `upgrade` or `update` runs it on every app afterwards |
| `box status` | One screen: each app's service, address, version and last test, disk, memory, then the problems found. Exits 0 without a problem, 1 with one, 2 when it cannot read the state. `--refresh` asks GitHub for the latest versions, kept 6 hours |
| `box logs <app>` | The last 100 lines of the app's journal. `-f` follows it, `-n <lines>` sets how many |
| `box chpasswd <user>` | Changes your password: system, site, qBittorrent, FileBrowser Quantum. Jellyfin has its own, changed in its settings. Without a terminal: `BOX_PASSWORD=<password> box chpasswd <user>` |
| `box fix-downloads <user>` | Makes files moved (`mv`) into the download folders openable from the web again |
| `box media-access jellyfin <folder>` | Lets Jellyfin read a library folder and what is added to it later, and nothing else in your home. Run it again after moving files in from elsewhere |
| `box ftp-guest add` | Makes `ftpguest`, an FTP account that only reads `~/torrents/rtorrent` and `~/torrents/qbittorrent`: no upload unless allowed, no SSH. Its random password is in `/root/.ftpguest.info`; `box ftp-guest passwd` changes it, `box ftp-guest remove` deletes the account. Needs vsftpd. Run `add` again after installing the other client |
| `box ftp-guest add --expiresInDays <days>` | The same, for that many days: then no login works, and what is under way is cut. Run `add` again with it to move the date, or to open an access that ended. Without it, no limit |
| `box ftp-guest add --uploadAllowed` | The same, and the guest can add files to `~/torrents/guest-uploads`, never replace or delete one. Nothing limits their size: a guest can fill the disk. To stop the uploads, `remove` the guest, which leaves you the files, and `add` it again |
| `box rtx` | Installs or removes ruTorrent plugins and themes |
| `box list` | The apps and what they are |
| `box uninstall` | Removes every app, then swizzin itself. Your user, their home and the packages swizzin installs for itself stay |

## Security updates

swizzin upgrades the system once, at setup, then only its apps: it does not apply Debian's security fixes. The `unattended-upgrades` package does, every day:

```bash
apt-get install -y unattended-upgrades
dpkg-reconfigure -plow unattended-upgrades
```

It does not cover the packages of other repositories (Jellyfin, Node.js), and never reboots the server: a kernel fix waits for the next reboot.

## More

- [Server tuning for seeding](docs/server-tuning.md): the settings that depend on your disks and your line.
- [Test matrix](docs/test-matrix.md): what to check for each app.
- [Contributing](CONTRIBUTING.md): how the scripts are written, and how to move a pinned version.
- [Changelog](CHANGELOG.md).

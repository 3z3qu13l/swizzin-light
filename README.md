<h1 align="center">swizzin-light</h1>

<p align="center">A seedbox for one person: eleven apps, one user, one command.</p>

<p align="center">
  <a href="#install"><b>Install</b></a> &nbsp;&nbsp;&nbsp;
  <a href="https://github.com/3z3qu13l/swizzin-light/wiki"><b>Wiki</b></a> &nbsp;&nbsp;&nbsp;
  <a href="CHANGELOG.md"><b>Changelog</b></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/dashboard-dark.png">
    <img src="docs/images/dashboard-light.png" width="100%" alt="The dashboard: storage, processor and memory, active downloads, and the apps to open">
  </picture>
</p>

<p align="center"><sub>The dashboard, on made-up data.</sub></p>

Download with rTorrent or qBittorrent, watch with Jellyfin, share a file with a link. Every web page sits behind one server, over HTTPS, and `box` installs, checks and updates it all.

<p align="center">
  <img src="docs/images/terminal.gif" width="100%" alt="box install jellyfin installs the app and its web address; box status lists every app and finds no problem">
</p>

## What you get

| To | App | Where |
|---|---|---|
| **Download** | rTorrent, with ruTorrent as its page | `/rutorrent/` |
| | qBittorrent | `/qbittorrent/` |
| **Watch** | Jellyfin, for you and the viewers you add | `/jellyfin/` |
| **Share** | FileBrowser Quantum: your files in a browser, and links to them | `/filebrowserquantum/` |
| | vsftpd: FTP over TLS, with an account for a guest | port 21 |
| **Connect** | WireGuard: a VPN from your phone and your computer to the server | UDP port 51820 |
| **Manage** | [swizdash](https://github.com/3z3qu13l/swizzin-dashboard), the dashboard above | port 8444 |
| | Let's Encrypt, the certificate of your domain | |

nginx, in front of them all, is always installed, and ffmpeg comes with ruTorrent. [More on each app](https://github.com/3z3qu13l/swizzin-light/wiki/Apps).

## Install

On **Debian 12 or 13, amd64**, a fresh server if possible, as root (`su -` or `sudo -i`):

```bash
apt-get -o DPkg::Lock::Timeout=600 update
apt-get -o DPkg::Lock::Timeout=600 install -y git
git clone https://github.com/3z3qu13l/swizzin-light.git /etc/swizzin
bash /etc/swizzin/setup.sh && . ~/.bashrc
```

It asks for a user name, a password and the apps. rTorrent and qBittorrent are built on your server: minutes on a fast one, an hour or more on a small one.

<details>
<summary><b>Good to know before you start</b></summary>

- Not `su` alone: it keeps your user's `PATH`, and setup would not find `cracklib-check`.
- The user it creates is swizzin's only one. They have sudo, and their password opens SSH, the site and the apps, except Jellyfin.
- After a failure, run it again: it keeps the user it already created. It exits with an error when an app is not installed, or when the `--post-command` fails.
- A server that runs swizzin cannot be converted: install swizzin-light on a new system.

</details>

<details>
<summary><b>Install without questions</b></summary>

The password goes in `BOX_PASSWORD` (`--pass <password>` works too, but every account of the server can read it in the process list):

```bash
BOX_PASSWORD=<password> bash /etc/swizzin/setup.sh --unattend rtorrent rutorrent swizdash --user <name>
```

`--env <file>` reads the answers from a file: see [unattended.example.env](unattended.example.env). `--local` uses the clone it is run from: if `/etc/swizzin` does not exist, setup links the clone's folder there, else it adds `/etc/swizzin/.dev.lock`. Either way, `box update` then leaves the code alone.

[Every option](https://github.com/3z3qu13l/swizzin-light/wiki/Installation)

</details>

## Every day

| Command | What it does |
|---|---|
| `box install jellyfin` | Adds an app |
| `box status` | The whole server on one screen, and what is wrong, a certificate about to end included |
| `box upgrade --all` | Updates swizzin-light, then the apps, but rTorrent, qBittorrent and nginx, which are upgraded by name, and Jellyfin, which `apt upgrade` does |
| `box logs qbittorrent -f` | Follows an app's log |
| `box chpasswd <user>` | Changes your password everywhere but in Jellyfin |
| `box ftp-guest add --expiresInDays 7` | Opens your downloads, read-only, to someone for a week |
| `box wireguard add phone` | Lets your phone in the VPN: it shows the QR code to scan |

`box help` prints them all, and the wiki [explains them](https://github.com/3z3qu13l/swizzin-light/wiki/The-box-commands).

## Kept safe

- **Guessed passwords are banned**: fail2ban watches SSH, the site, FTP, FileBrowser Quantum, its shared links and Jellyfin.
- **The web apps answer only through nginx**, over HTTPS. Their own ports are closed to the Internet, and to the server's other users.
- **Your keys stay yours**: the apps that run under your account cannot read `~/.ssh` and `~/.gnupg`.
- **Others never get your password**, which opens SSH: Jellyfin has its own, in `/root/.jellyfin.info`, and an FTP guest too, in `/root/.ftpguest.info`.
- **An upgrade by `box` that fails is undone**: when the new version of an app does not answer, the former one is put back. For rTorrent and qBittorrent, whose own settings may be the cause, `box` gives you the command that does it, when it still has a former version.

One thing is left to you: swizzin-light does not apply Debian's security fixes. `apt-get install -y unattended-upgrades`, then `dpkg-reconfigure -plow unattended-upgrades`, does it every day ([what it covers](https://github.com/3z3qu13l/swizzin-light/wiki/Updating-and-uninstalling#security-updates-of-the-system)). It does not cover Jellyfin and Node.js, which have their own apt repositories: run `apt update && apt upgrade` for them, and for the rest of the system.

## More

- [Server tuning for seeding](docs/server-tuning.md): the settings that depend on your disks and your line.
- [Contributing](CONTRIBUTING.md): how the scripts are written, and the [test matrix](docs/test-matrix.md).

swizzin-light is a reduced version of [swizzin](https://github.com/swizzin/swizzin), under the same license ([GPL-3.0](LICENSE)).

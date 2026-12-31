# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

First version, reduced from [3z3qu13l/swizzin](https://github.com/3z3qu13l/swizzin) at `a740c91a` (2026-12-28), whose [changelog](https://github.com/3z3qu13l/swizzin/blob/a740c91a/CHANGELOG.md) has what came before.

### Added

- `box ftp-guest add`: an FTP account that only reads the downloads of rTorrent and qBittorrent, for transfers of many files. It has no SSH and can write nothing. `--expiresInDays <days>` ends its access after that many days, `--uploadAllowed` lets it add files to `~/torrents/guest-uploads`, without replacing or deleting any.

### Changed

- swizdash 0.1.40: its page installs rTorrent, qBittorrent and Jellyfin too, stops an install after 6 hours, no longer 2, and the update command it shows for Jellyfin takes its web interface too.
- One user, the one `setup.sh` creates, on Debian 12 or 13, amd64.
- nginx is always installed, before any app, and goes last: `box remove nginx` refuses while another app is installed. Every web app listens on 127.0.0.1 behind it once installed.
- One version of rTorrent (0.16.32) and of qBittorrent (5.3.2): no menu, no Debian package. swizdash needs Node.js 26.
- The local firewall covers the ports of qBittorrent, FileBrowser Quantum and Jellyfin only.
- ruTorrent's nginx config always goes to the user's own PHP and rTorrent.
- Jellyfin's nginx config includes `snippets/proxy-app.conf` like the other apps: Jellyfin gets the address the browser asked for as `Host`, and uploads have no size limit.
- Jellyfin's admin has a password of its own, made by the install and kept in `/root/.jellyfin.info`, no longer the user's, which opens SSH and sudo: the login of Jellyfin is open to the Internet. `box chpasswd` does not change it. A Jellyfin already installed keeps its login, without that file: if it is still the user's password, change it in Jellyfin's settings.
- `box upgrade rtorrent` and `box upgrade qbittorrent` end at once when the version swizzin builds is installed and runs. `RTORRENT_REBUILD=yes` and `LIBTORRENT_REBUILD=yes` build it again, as a patch of yours in `/root` does for rTorrent.
- `box upgrade --all` says that Jellyfin and Node.js are upgraded by apt, and the README too.
- When a new rTorrent or qBittorrent does not start, `box upgrade` prints the command that puts the former one back. The README said it was put back.
- Passwords cannot start or end with a space: FileBrowser Quantum refused them, and kept the old one.
- `box install letsencrypt` stops on a value of `LE_DEFAULTCONF`, `LE_BOOL_CF` or `LE_CF_ZONEEXISTS` other than yes and no, which it read as no.
- ruTorrent keeps its own `conf/config.php`, and swizzin's settings are in `conf/config.local.php`: nine settings of the recent versions were missing. Yours go in `conf/users/<user>/config.php`, but `$enabledOrigins` and `$profilePath`, which ruTorrent uses sooner, in `conf/config.php`. A `config.php` you edited stays, until a release of ruTorrent changes it.
- `box update` names the nginx configs that swizzin writes otherwise since they were written, a protection added to one included, and those of an app moved to another port: it does not write them again, `box upgrade nginx` does, and nothing said so. It does not name one that only you changed or deleted, once `box upgrade nginx` has written it. It no longer writes over the settings of the download listings (`snippets/fancyindex.conf`) when their theme has a new version.
- `box status` names a Let's Encrypt certificate that ends in less than 14 days, and `box test` checks them all: nothing said that a renewal failed before the browsers refused the site.
- `box remove qbittorrent` keeps the settings as `qBittorrent.conf.bak`, as it does for rTorrent: the next install wrote over them.
- `box test vsftpd` logs in as you over TLS, and fails when vsftpd takes the login without it.
- What bans an address does so after the same count, 10 refused logins in 10 minutes: SSH, the site and FTP banned after 5, the shares of FileBrowser Quantum after 20. Another count goes in `/etc/fail2ban/jail.d/swizzin-sshd.local`, `swizzin-nginx.local` or `swizzin-vsftpd.local`: a `maxretry` of yours under `[DEFAULT]` no longer counts for SSH. A new qBittorrent bans after 10 too.
- FileBrowser Quantum's WebDAV (`/filebrowserquantum/dav/`), its files as a network drive, is closed: one way in less from the Internet.
- `unattended.example.env` has no password any more: `setup.sh` makes one. It says so when the one you give is weak, which `--env` and `--skip-cracklib` accept.

### Fixed

- The apps that run under your account can no longer write `~/.pam_environment`, which SSH reads at each login on Debian 12. `box update` restarts them once.
- A Ctrl-C or a lost SSH session during `box chpasswd` no longer leaves qBittorrent or FileBrowser Quantum stopped, nor Jellyfin during `box upgrade nginx`: the same command again said it was done, and left it so.
- fail2ban bans an address after 10 refused logins on Jellyfin in 10 minutes. nginx limits the tries at FileBrowser Quantum's login too, which it limited by itself only.
- fail2ban bans an address after 10 refused logins on FileBrowser Quantum in 10 minutes, as for its shares.
- `box remove` leaves vsftpd, Jellyfin, qBittorrent and rTorrent as they were when apt refuses to remove them: the app stayed stopped, without its service or vsftpd's guest.
- `box upgrade nginx` uses the configs it writes before it upgrades the package: when apt failed, nginx kept the former ones.
- The build of qBittorrent said that its temporary swap was enabled when the system had refused it (btrfs, a container). It says so now, and goes on. It takes that swap only when the disk has room for it, for the build and for the 5 GB under which rTorrent closes the torrents it downloads: it could fill the disk, then stopped. The build of rTorrent gets it too, on a server with less than 4 GB of memory.
- The menus of `box` and `rtx` no longer show whiptail's own help as a list of apps when there is nothing to choose.
- An install of ruTorrent that a power cut stopped during its download starts it again: the next one took what was there for ruTorrent, and said it was installed.
- `box upgrade rutorrent` checks that the files you changed are put back, and keeps its copy of them when one is not: it deleted it all the same. A copy left by an earlier upgrade is no longer written over.
- The help links go to swizzin-light's wiki, no longer to the docs of swizzin, which describe other apps and settings.
- The password `setup.sh` makes when it is given an empty one is no longer shown, only the file it is in: a host that runs setup on its own keeps what it prints.
- fail2ban closes the ports SSH and FTP listen on, no longer 22 and 21 whatever their config, and never one of SSH's to those who guess a site password when it has several. Run `box update` after a change of port: `box test nginx` and `box test vsftpd` say so.
- The configs of nginx, fail2ban, ruTorrent's PHP and the local firewall are replaced whole: a full disk leaves the former ones.
- The club-QuickBox theme is made aside, then put in place, at its install and at each update: a download that was cut stayed there as it was.
- `box test` checks that your password opens FileBrowser Quantum, and follows Jellyfin and vsftpd to the port of their settings. After a change of qBittorrent's port, it says to run `box upgrade nginx`, no longer `box update`, which did not repair it.
- qBittorrent builds on Debian 12 again: the build did not find `qt6-swizzin`.
- `/root/dist` keeps the installed build and the one before it only, and `box remove rtorrent` deletes rTorrent's.
- A `box` interrupted by Ctrl-C or a lost session keeps the lock until what it started ends: two could work on the same app at once. `rtx` and `uninstall` run by hand take it too.
- `box update` rewrites the services of rTorrent, qBittorrent and FileBrowser Quantum when they changed, and puts the former one back when the new one does not stay up. It fetches before it touches local changes.
- `box chpasswd` fails, and names them, when qBittorrent or FileBrowser Quantum keeps the old password.
- FileBrowser Quantum's password no longer goes through the environment of a process of the user's, which their other apps can read.
- The rule of an app's local port is in place before nginx sends anything there, and comes from nginx's conf: an app could claim the port of another in its settings. Jellyfin never gets the site password a browser sends by habit.
- vsftpd has its config before its package, and its ban before its first start.
- The apps that run as the user no longer reach their systemd session, which could run a command out of the sandbox.
- An install of nginx fails when nginx refuses its config or does not start, and one of Jellyfin when it cannot be kept on 127.0.0.1. `box test` checks that the apps listen there only.
- rTorrent and qBittorrent get 5 minutes to stop, not 90 seconds, and rTorrent the sandbox of ruTorrent.
- rTorrent and qBittorrent, which read what peers and trackers send, get the limits swizdash has on system calls and kinds of network, as do the commands they start: a flaw in one of them reaches less of the kernel. `box update` restarts both once. A script of yours that they start and that fails since, a 32-bit program or a browser with its own sandbox for example, needs these limits off: `systemctl edit rtorrent@<user>` (or `qbittorrent@<user>`), with the lines below, then `systemctl restart` it.

  ```ini
  [Service]
  SystemCallFilter=
  SystemCallArchitectures=
  RestrictAddressFamilies=
  RestrictNamespaces=no
  ```

  A drop-in of yours that already sets `SystemCallFilter=` or `RestrictAddressFamilies=` to a list of what is allowed now adds to these limits: put the same setting, empty, on the line before to keep your list alone.
- `box remove qbittorrent` deletes the list of torrents when asked to.
- An upgrade checks an app that crashes in a loop, and puts the former version back when the new one does not answer either and there is a copy of its data: it was taken for one the admin stopped, replaced unchecked and reported as upgraded. The older copies of the data go only once the new version answered. rTorrent and qBittorrent are checked too.
- An upgrade put back also gets its own swizdash units, and never loses a file whose copy is gone. It deletes only swizzin's copies of the data, now named `<file>.swizzin-<version>.bak`.
- Kept settings that cannot be read whole are copied aside, never written in part.
- A third-party apt repository is tried before it is put in place, and its packages alone are read.
- The apps that run as the user can no longer change what a bash login reads (`.bashrc`, `.profile`, `~/bin`, the units of their systemd...), nor reach the keys through another process: change these files over SSH, then restart the apps, as an editor may replace the file. The missing ones are made, with a `.bash_profile` that reads `.profile`.
- `box update` installs ruTorrent's third-party plugins again when their version or swizzin's patch changed, and keeps in `/root` what was changed in them.
- `box install jellyfin` goes on after one that was cut right after it made the admin, and `box remove jellyfin` ends when its package or its repository is missing. Jellyfin's settings are closed to the other accounts.
- `box test` fails when fail2ban is stopped, when a jail does not run and nobody turned it off, and when swizdash does not answer. It takes names only, no path to another script.
- `box upgrade rutorrent` says when it could not check the new version, rTorrent being stopped.
- A value of swizzin's own store is replaced whole or not at all.
- `box status` shows the version of every app, and a newer one of FileBrowser Quantum and ruTorrent.
- ruTorrent is not marked installed when ffmpeg could not be, and non-free is enabled on any Debian mirror.
- `box upgrade nginx` fails when an app's config is refused, and rewrites the download listings in place, and `box update` repairs an empty ruTorrent conf.
- ruTorrent's country database is downloaded as the user, once a week, not as root every day.
- The sudo path of `box` is in `/etc/sudoers.d/swizzin-path`, no longer `secure_path`.

### Removed

- `qbt` (qbittorrent-cli), which came with qBittorrent, in its latest version, and which nothing here uses. It goes with the next build of qBittorrent.
- The copy of the club-QuickBox theme kept for a day GitHub does not provide it: ruTorrent then installs without it, and `box rtx install-theme club-QuickBox` adds it.
- The `debug` command: `box logs <app> -f`.
- The packages php-xmlrpc, php-bcmath and ccze, which nothing uses. They stay on a server that has them.
- The other 60 apps, with `box adduser`, `box deluser`, the disk quotas (`setdisk`) and one instance per user.
- Ubuntu and arm64.
- ruTorrent's public share links (`filemanager-share`): share with FileBrowser Quantum.
- fpm and its Ruby gems: `dpkg-deb` packages the builds.
- The steps that repaired servers set up by older versions.

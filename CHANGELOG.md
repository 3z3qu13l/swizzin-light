# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

First version, reduced from [3z3qu13l/swizzin](https://github.com/3z3qu13l/swizzin) at `a740c91a` (2026-12-28), whose [changelog](https://github.com/3z3qu13l/swizzin/blob/a740c91a/CHANGELOG.md) has what came before.

### Changed

- One user, the one `setup.sh` creates, on Debian 12 or 13, amd64.
- nginx is always installed, before any app, and goes last: `box remove nginx` refuses while another app is installed. Every web app listens on 127.0.0.1 behind it once installed.
- One version of rTorrent (0.16.32) and of qBittorrent (5.3.2): no menu, no Debian package. swizdash needs Node.js 26.
- The local firewall covers the ports of qBittorrent, FileBrowser Quantum and Jellyfin only.
- ruTorrent's nginx config always goes to the user's own PHP and rTorrent.
- Jellyfin's nginx config includes `snippets/proxy-app.conf` like the other apps: Jellyfin gets the address the browser asked for as `Host`, and uploads have no size limit.

### Removed

- The other 60 apps, with `box adduser`, `box deluser`, the disk quotas (`setdisk`) and one instance per user.
- Ubuntu and arm64.
- ruTorrent's public share links (`filemanager-share`): share with FileBrowser Quantum.
- The steps that repaired servers set up by older versions.

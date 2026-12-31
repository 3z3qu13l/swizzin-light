# Test matrix

What to test for each app, and what "it works" means for each `box` command. Never on a production server: use a test VM with a snapshot. Debian 13 first; Debian 12 for the install and test of the apps a change touches (older nginx, PHP and Qt).

## What "it works" means

- `box install <app>`: exits 0, `box test <app>` passes. Run again after a failure at any step, it ends the install. The app listens on 127.0.0.1 only, or on its public port for vsftpd and WireGuard.
- `box upgrade <app>`: the app runs again on its settings and data. A failed upgrade leaves the former version running, but for a new rTorrent or qBittorrent that is installed and does not start: `box` then prints the command that puts the former one back, when `/root/dist` has one.
- `box remove <app>`: exits 0, no unit in `systemctl --failed`, nothing left in `/etc/nginx/apps`, `/etc/systemd/system` and `/install`. It asks before deleting data (`<APP>_PURGE`, default no); the downloads always stay. A reinstall finds the kept data.
- `box test <app>`: passes with the app running, fails with it stopped.
- `box chpasswd <user>`: the new password opens SSH, the site and the apps marked below, the old one no longer does.

## Matrix

An empty cell: the command does nothing special there. A `—` cell: the command does not exist for that app.

| App | Web | Upgrade | Remove | chpasswd | Env | Notes |
|---|---|---|---|---|---|---|
| ffmpeg | | — | ☐ | | | Refuses to be removed while ruTorrent is installed |
| filebrowserquantum | `/filebrowserquantum/` | ☐ | ☐ | ☐ | `FILEBROWSERQUANTUM_PURGE` | A reinstall keeps `config.yaml`, only its port and address set anew, and its login turned on again (`noauth: true` goes); WebDAV (`/filebrowserquantum/dav/`) answers 404; 10 wrong passwords in 10 minutes at its login or on a share ban the address (`fail2ban-client status swizzin-refused`) |
| jellyfin | `/jellyfin/` | — | ☐ | | `JELLYFIN_PURGE` | Its admin is the swizzin user, with a password of its own in `/root/.jellyfin.info`: the user's does not open it; 10 wrong passwords in 10 minutes ban the address (`fail2ban-client status swizzin-refused`); `127.0.0.1` is in `KnownProxies` of `/etc/jellyfin/network.xml`, next to the admin's own; until its first-run wizard is done, only root, nginx and the user reach its ports; box remove takes back the `box media-access` entries; answered no to the data question, `jellyfin-server` stays in dpkg `rc` state, since its purge deletes the library |
| letsencrypt | | — | — | | `LE_*` | Needs a real domain name; behind a NAT, asks for the public address of the Cloudflare record (`LE_IP`); creates no lock: `box test` runs its test, and `box status` names a certificate that ends in less than 14 days, once `/etc/nginx/ssl` has one; vsftpd and swizdash get the certificate too |
| nginx | site | ☐ | ☐ | | `apache2` (setup) | Installed before the first app; `box remove nginx` refuses while another app is installed, and copies `/etc/nginx` and `/etc/php` to `/root/nginx-saved-*`; 10 wrong site passwords in 10 minutes ban the address for 1 hour, never from SSH, its /64 over IPv6 (`nginx-http-auth-net6`); `access.log` shows `?***` for `curl -k 'https://127.0.0.1/x?apikey=secret'`; after `sed -i '/limit_req/d' /etc/nginx/apps/jellyfin.conf` and `rm -r /var/lib/swizzin/db/nginx-conf`, `box update` names Jellyfin's config, and `box upgrade nginx` repairs it |
| qbittorrent | `/qbittorrent/` | ☐ | ☐ | ☐ | `LIBTORRENT_VERSION`, `LIBTORRENT_REBUILD`, `QBITTORRENT_PURGE` | Built on the server, both libtorrent branches; Debian 12 installs `qt6-swizzin`; a reinstall keeps the torrents and writes new settings, the former ones stay as `qBittorrent.conf.bak`; an upgrade at the version swizzin builds ends at once, and builds with `LIBTORRENT_REBUILD=yes` |
| rtorrent | | ☐ | ☐ | | `RTORRENT_REBUILD`, `RTORRENT_REMOVE_CONFIRM` | Built on the server; box remove also removes ruTorrent (asks first; no keeps both and exits 10); `~/.rtorrent.rc` stays as `~/.rtorrent.rc.bak`; a failed build leaves the installed rTorrent running; an upgrade at the version swizzin builds ends at once, and builds with `RTORRENT_REBUILD=yes` |
| rutorrent | `/rutorrent/` | ☐ | ☐ | | `RUTORRENT_PURGE` | Needs rtorrent; also `box rtx`; runs as the user (`systemctl show -p User swizzin-rutorrent@<user>`); kept settings go to `/root/rutorrent-profiles.kept` and come back at the next install; an API client without `Origin` gets in, a page of another site does not |
| swizdash | port 8444 | ☐ | ☐ | | `SWIZDASH_PURGE` | Its page installs every app but nginx, letsencrypt and wireguard: it sends you to SSH for the last two; an upgrade whose release does not answer puts the previous one back |
| vsftpd | FTP 21 | — | ☐ | | | TLS 1.0 refused, and a login without TLS; 10 wrong passwords in 10 minutes ban the address for 1 hour, on the port `listen_port` gives after a `box update`; passive connections on TCP 32002-32101; box remove deletes the FTP guest too |
| wireguard | UDP 51820 | — | ☐ | | `WIREGUARD_*` | Upgraded by apt; in a container whose host has no WireGuard module, the install fails and adds nothing; a tunnel of the admin's (`/etc/wireguard/wg0.conf`) stays up through the install and the removal, which then keeps `wireguard-tools`; a reinstall over kept data lets the same devices in |

## Commands that are not about one app

- `setup.sh`: attended, `--unattend`, `--env`; run again after a failure, it keeps the user.
- `box update` twice in a row: the second one changes nothing and warns about nothing, but an nginx config that waits for `box upgrade nginx`.
- The local ports: `nft list table inet swizzin_local` holds qBittorrent's, FileBrowser Quantum's and Jellyfin's; `runuser -u nobody -- curl http://127.0.0.1:<qBittorrent's port>/` gets "Connection refused", also after a reboot.
- `box media-access jellyfin <folder>`: Jellyfin reads the folder and what is added to it, not the rest of the home.
- `box ftp-guest add`, then `passwd`, then `remove`: over FTP with TLS, the guest lists and downloads both folders, `/etc/passwd`, an upload and a deletion are refused, SSH refuses it; the user's own FTP still works, also after a reboot; `remove` leaves no account and no file.
- `box ftp-guest add --expiresInDays 1 --uploadAllowed`: the guest adds a file and a folder in `guest-uploads`; replacing, resuming, renaming or deleting one, and a transfer without TLS, are refused; the user reads and deletes what was sent. Once the date is past (`chage -E 0 ftpguest`), the login is refused, `box test vsftpd` passes, and `add` without `--expiresInDays` refuses to open it again. `remove` leaves the files, the user's.
- `box wireguard add phone`, its QR code scanned, the phone on its mobile network: `https://<the server's VPN address>/` answers 403, `/qbittorrent/` and port 8444 work (the browser warns about the certificate), and so does SSH; other sites open with the phone's own address (nothing else goes through the VPN); `box wireguard list` shows when it was last seen.
- With a second device: each still connects after a reboot, and neither reaches the other, also after `sysctl net.ipv4.ip_forward=1`. From the server, as the user, `curl http://<a computer's VPN address>:<a port it has open>` is refused, and `box test wireguard` fails after `nft delete table inet swizzin_wireguard`, until `systemctl restart wg-quick@wg-swizzin`. It passes after `systemctl restart nftables`. `box wireguard remove` of one cuts it at once, during a download of the other, which goes on.
- 10 wrong site passwords from a device ban its VPN address, not the other device's. A public address that is banned still connects to the VPN.
- `box fix-downloads <user>` after an `mv` into `~/torrents/rtorrent`, ruTorrent installed: the file opens at `/rtorrent.downloads/`.
- A Ctrl-C during `box upgrade filebrowserquantum`, then another `box`: it waits, and names what still runs.
- A lost SSH session during `box chpasswd <user>`, while qBittorrent is stopped: it starts again.
- `box remove vsftpd qbittorrent` while apt cannot work: both still run, and the FTP guest is there.
- `box update` with an app's unit changed by hand: written again, the app restarted.
- `box uninstall`: nothing left but the user, their home and what the command lists.

Update this page in the same pull request as a change that makes a cell or a note wrong.

#!/bin/bash
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/libtorrent
. /etc/swizzin/sources/functions/libtorrent

# the downloads always stay
user=$(_get_master_username)
conf=/home/${user}/.config/qBittorrent
ask_purge qbittorrent "Delete qBittorrent's torrents and settings in ${conf}?" && purge=1
remove_unit "qbittorrent@${user}"
if [[ -n $purge ]]; then
    rm_as_user "$user" "$conf"
else
    echo_info "qBittorrent's torrents and settings stay in ${conf}: a new install uses the torrents again, with new settings"
fi
# swizzin's packages (libtorrent-rasterbar, qt6-swizzin, zlib-ng) are in no apt source: apt stops the script on a
# name it does not know
for pkg in qbittorrent-nox libtorrent-rasterbar qt6-swizzin zlib-ng; do
    check_installed "$pkg" && apt_remove "$pkg"
done
libtorrent_remove_leftovers

_download_listing_drop qbtindex torrents/qbittorrent
nginx_app_remove qbittorrent
rm /install/.qbittorrent.lock

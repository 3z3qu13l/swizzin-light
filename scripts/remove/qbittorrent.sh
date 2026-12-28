#!/bin/bash
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/libtorrent
. /etc/swizzin/sources/functions/libtorrent

# the downloads always stay. Its list of torrents is not with its settings
user=$(_get_master_username)
conf=/home/${user}/.config/qBittorrent
torrents=/home/${user}/.local/share/qBittorrent
ask_purge qbittorrent "Delete qBittorrent's settings and list of torrents in ${conf} and ${torrents}? The downloads stay." && purge=1
remove_unit "qbittorrent@${user}"
if [[ -n $purge ]]; then
    rm_as_user "$user" "$conf" "$torrents"
else
    echo_info "qBittorrent's settings and list of torrents stay in ${conf} and ${torrents}: a new install uses the torrents again, with new settings"
fi
apt_remove_installed qbittorrent-nox libtorrent-rasterbar qt6-swizzin zlib-ng
libtorrent_remove_leftovers

_download_listing_drop qbtindex torrents/qbittorrent
nginx_app_remove qbittorrent
rm /install/.qbittorrent.lock

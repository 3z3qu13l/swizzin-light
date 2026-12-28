#!/bin/bash
# qBittorrent Installer for swizzin
# Author: liara
# settings-kept: box remove asks about the torrents, the settings are written again: qBittorrent's login and port are swizzin's

#shellcheck source=sources/functions/qbittorrent
. /etc/swizzin/sources/functions/qbittorrent
#shellcheck source=sources/functions/libtorrent
. /etc/swizzin/sources/functions/libtorrent
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx
#shellcheck source=sources/functions/build
. /etc/swizzin/sources/functions/build
#shellcheck source=sources/functions/units
. /etc/swizzin/sources/functions/units

qbittorrent_build

user=$(_get_master_username)
unit_write qbittorrent@ "$(qbittorrent_unit)" || exit 1
qbittorrent_config "$user" || exit 1
nginx_app_setup qbittorrent qBittorrent
echo_progress_start "Starting qBittorrent"
systemctl enable -q --now "qbittorrent@${user}" >> "$log" 2>&1
echo_progress_done
app_must_start qBittorrent "qbittorrent@${user}" wait_http "http://127.0.0.1:$(qbittorrent_webui_setting "$user" Port)/" 300

touch /install/.qbittorrent.lock
echo_success "qBittorrent installed"

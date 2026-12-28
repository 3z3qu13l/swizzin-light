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
#shellcheck source=sources/functions/fpm
. /etc/swizzin/sources/functions/fpm
#shellcheck source=sources/functions/units
. /etc/swizzin/sources/functions/units
#shellcheck source=sources/functions/localguard
. /etc/swizzin/sources/functions/localguard

qbittorrent_build

user=$(_get_master_username)
unit_write qbittorrent@ %i "qBittorrent-nox for %i" /usr/bin/qbittorrent-nox
qbittorrent_config "$user" || exit 1
# before its first start: only the master, nginx and root reach its port
local_guard_update qbittorrent
echo_progress_start "Starting qBittorrent"
systemctl enable -q --now "qbittorrent@${user}" >> "$log" 2>&1
echo_progress_done
nginx_app_setup qbittorrent qBittorrent
app_must_start qBittorrent "qbittorrent@${user}" wait_http "http://127.0.0.1:$(qbittorrent_webui_setting "$user" Port)/" 300

touch /install/.qbittorrent.lock
echo_success "qBittorrent installed"

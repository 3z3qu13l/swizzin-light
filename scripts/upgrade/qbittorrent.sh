#!/bin/bash
# qBittorrent upgrader
# Author: liara
# no-rollback: the installed release is replaced only once the new one is built, and one that does not stay up is named

#shellcheck source=sources/functions/qbittorrent
. /etc/swizzin/sources/functions/qbittorrent
#shellcheck source=sources/functions/libtorrent
. /etc/swizzin/sources/functions/libtorrent
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/build
. /etc/swizzin/sources/functions/build

qbittorrent_build
# restarted below: also one started during the build
unit=qbittorrent@$(_get_master_username)
running=()
if unit_wanted "$unit"; then running=("$unit"); fi
restart_checked qBittorrent "${running[@]}" || exit 1
echo_success "qBittorrent upgraded"

#!/bin/bash
# qBittorrent upgrader
# Author: liara
# no-rollback: the installed release is replaced only once the new one is built. When that one does not stay up,
# box gives the command that puts the former one back (build_restart)

#shellcheck source=sources/functions/qbittorrent
. /etc/swizzin/sources/functions/qbittorrent
#shellcheck source=sources/functions/libtorrent
. /etc/swizzin/sources/functions/libtorrent
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/build
. /etc/swizzin/sources/functions/build

unit=qbittorrent@$(_get_master_username)
if qbittorrent_current; then
    echo_info "qBittorrent ${qbittorrent_version} is already installed, it is not built again (LIBTORRENT_REBUILD=yes does it)"
    if unit_stale "$unit" /usr/bin/qbittorrent-nox; then build_restart qBittorrent "$unit" "$qbittorrent_version" qbittorrent-nox || exit 1; fi
    exit 0
fi
qbittorrent_build
# restarted below: also one started during the build
! unit_wanted "$unit" || build_restart qBittorrent "$unit" "$qbittorrent_version" qbittorrent-nox || exit 1
echo_success "qBittorrent upgraded"

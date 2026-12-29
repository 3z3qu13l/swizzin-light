#!/bin/bash
# rtorrent upgrade/reinstall script
# Author: liara
# no-rollback: restore_old_rtorrent reinstalls the former packages when the new ones cannot be installed. Once
# they are, they stay: a line of the .rtorrent.rc can keep rTorrent from starting, which the former one would not repair.
# box gives the command that puts them back then (build_restart)

#shellcheck source=sources/functions/rtorrent
. /etc/swizzin/sources/functions/rtorrent

unit=rtorrent@$(_get_master_username)
if rtorrent_current; then
    echo_info "rTorrent ${rtorrent_version} is already installed, it is not built again (RTORRENT_REBUILD=yes does it)"
    if unit_stale "$unit" /usr/bin/rtorrent; then build_restart rTorrent "$unit" "$rtorrent_version" rtorrent libtorrent-rakshasa || exit 1; fi
    exit 0
fi

# its EXIT trap is replaced by restore_old_rtorrent, which calls tmp_exit, while the packages are replaced
tmp_exec

echo_progress_start "Checking rTorrent Dependencies ... "
depends_rtorrent
echo_progress_done
# the installed packages are copied aside: a build of the same version overwrites them in /root/dist
old_debs=()
rollback=$(mktemp -d)
tmp_cleanup_add "$rollback"
for p in libtorrent-rakshasa rtorrent; do
    v=$(dpkg-query -W -f='${Version}' "$p" 2> /dev/null)
    [[ -f /root/dist/${p}_${v}.deb ]] && cp "/root/dist/${p}_${v}.deb" "$rollback/" && old_debs+=("$rollback/${p}_${v}.deb")
done
# the build leaves the installed rTorrent alone: one that restarts meanwhile, or after a failed build, still finds it
build_rtorrent
# after the build, which takes minutes: one started meanwhile gets the new version too
wanted=
if unit_wanted "$unit"; then wanted=1; fi

# from here until the new rTorrent is installed, put the previous one back if the upgrade stops
restore_old_rtorrent() {
    if ((${#old_debs[@]})); then
        echo_warn "rTorrent upgrade failed, reinstalling the previous version"
        dpkg -i "${old_debs[@]}" >> "$log" 2>&1 && apt-mark hold rtorrent >> "$log" 2>&1
    else
        echo_error "rTorrent upgrade failed and no previous package was found to reinstall: run box upgrade rtorrent again"
    fi
    tmp_exit
}
trap restore_old_rtorrent EXIT

install_rtorrent
# last check before the rollback is dropped: the version built is the one installed
if [[ $(dpkg-query -W -f='${db:Status-Status} ${Version}' rtorrent 2> /dev/null) != "installed $rtorrent_version" ]]; then
    echo_error "The new rTorrent was not installed, check $log"
    exit 1
fi
trap tmp_exit EXIT
tmp_exec_restore

[[ -z $wanted ]] || build_restart rTorrent "$unit" "$rtorrent_version" rtorrent libtorrent-rakshasa || exit 1
echo_success "rTorrent upgraded"

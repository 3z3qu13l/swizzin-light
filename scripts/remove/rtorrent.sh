#!/bin/bash
#shellcheck source=sources/functions/rtorrent
. /etc/swizzin/sources/functions/rtorrent

if [[ -f /install/.rutorrent.lock ]]; then
    # RTORRENT_REMOVE_CONFIRM=yes or no answers without a question
    if ! { [[ $RTORRENT_REMOVE_CONFIRM == yes ]] || { [[ -z $RTORRENT_REMOVE_CONFIRM ]] && ask "This will remove ruTorrent too. Continue?" Y; }; }; then
        echo_info "rTorrent and ruTorrent kept"
        exit 10
    fi
    # before rTorrent: without it a ruTorrent left behind only shows errors
    if ! bash /usr/local/bin/swizzin/remove/rutorrent.sh || [[ -f /install/.rutorrent.lock ]]; then
        echo_error "ruTorrent could not be removed, rTorrent kept"
        exit 1
    fi
fi
user=$(_get_master_username)
remove_unit "rtorrent@${user}"
# its folders, limits and scripts: out of the way of the next install, which writes its own, and never over an earlier copy
rc=/home/${user}/.rtorrent.rc
if [[ -e $rc || -L $rc ]]; then
    bak=${rc}.bak
    [[ -e $bak || -L $bak ]] && bak+=-$(date +%Y%m%d-%H%M%S)
    if _as_user "$user" mv -nT "$rc" "$bak" 2>> "$log"; then
        echo_info "The rTorrent settings are kept in ${bak}"
    else
        echo_warn "Could not move ${rc} to ${bak} (see $log), it stays there"
    fi
fi

echo_progress_start "Removing rTorrent and its library ... "
apt_remove_installed rtorrent libtorrent-rakshasa
rm -f /root/dist/{rtorrent,libtorrent-rakshasa}_*.deb
echo_progress_done

# the socket folder's entries (rtorrent_socket_acl)
sed -i "\|^a+ /run/${user} |d" "$(_user_tmpfiles "$user")" 2> /dev/null
rm /install/.rtorrent.lock

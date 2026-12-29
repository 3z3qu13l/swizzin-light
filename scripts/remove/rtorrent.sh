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
echo_progress_start "Removing rTorrent and its library ... "
apt_remove_stopped "rtorrent@${user}" rtorrent libtorrent-rakshasa
remove_unit "rtorrent@${user}"
# its folders, limits and scripts
_set_aside "$user" "/home/${user}/.rtorrent.rc" rTorrent
rm -f /root/dist/{rtorrent,libtorrent-rakshasa}_*.deb
echo_progress_done

# the socket folder's entries (rtorrent_socket_acl)
sed -i "\|^a+ /run/${user} |d" "$(_user_tmpfiles "$user")" 2> /dev/null
rm /install/.rtorrent.lock

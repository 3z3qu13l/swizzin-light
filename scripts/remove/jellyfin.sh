#!/usr/bin/env bash
#
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#
# first: when apt refuses, Jellyfin stays as it is. jellyfin-server's purge deletes the library and the jellyfin account: it is purged only on the answer below. The
# others (jellyfin, jellyfin-web, jellyfin-ffmpeg<N>) hold no data
apt_remove_installed jellyfin-server
others=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 'jellyfin*' 2> /dev/null | awk '$1 ~ /^[hir]/ && $2 != "jellyfin-server" {print $2}')
# shellcheck disable=SC2086 # one word per package
[[ -n $others ]] && apt_remove --purge $others
if [[ $(dpkg-query -W -f='${db:Status-Status}' jellyfin-server 2> /dev/null) =~ ^(installed|half|unpacked|triggers) ]]; then
    echo_error "jellyfin could not be removed, see $log"
    exit 1
fi
# apt remove, unlike purge, leaves its start link
systemctl disable -q jellyfin.service >> "$log" 2>&1
# killed when it took too long to stop
systemctl reset-failed jellyfin 2> /dev/null
# before the purge: it may delete the account, and its entries would stay under its uid, for the next account to get it
_media_access_drop jellyfin >> "$log" 2>&1
#
# its library database, metadata and settings stay, with the account that owns them, unless the master asks;
# JELLYFIN_PURGE=yes answers without a question
if ask_purge jellyfin "Delete Jellyfin's library database, metadata and settings in /var/lib/jellyfin and /etc/jellyfin?"; then
    # apt stops on a package that is gone with its settings, when its repository is too
    [[ $(dpkg-query -W -f='${db:Status-Status}' jellyfin-server 2> /dev/null) != config-files ]] || apt_remove --purge jellyfin-server
    rm -rf /var/lib/jellyfin
    # system.xml there says the server was set up: with the database gone, a reinstall would refuse to start
    rm -rf /etc/jellyfin
    rm -f /root/.jellyfin.info
else
    echo_info "Jellyfin's library and settings stay in /var/lib/jellyfin and /etc/jellyfin, and its password in /root/.jellyfin.info: a new install uses them again"
fi
firststart_drop jellyfin
rm -rf /var/log/jellyfin
rm -rf /var/cache/jellyfin
rm -rf /usr/share/jellyfin/web
# without them apt keeps querying the Jellyfin repository on every update
apt_repo_remove jellyfin /usr/share/keyrings/jellyfin-archive-keyring.gpg /etc/apt/sources.list.d/jellyfin.list
nginx_app_remove jellyfin
rm -rf /install/.jellyfin.lock

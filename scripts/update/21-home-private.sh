#!/bin/bash
# The clients' configs in the home (qBittorrent's password hash, rTorrent's sessions) stay closed to www-data and to Jellyfin.
# A few chmods, so it runs at every update and also closes what an app installed since opened.

user=$(_get_master_username)
# a missing home, a link or a root-owned home (SFTP chroot) is left as it is
[[ -d /home/$user && ! -L /home/$user && $(stat -c %U "/home/$user") == "$user" ]] || exit 0
errors=$(mktemp)
closed=$(_home_private "$user" 2> "$errors")
if [[ -n $closed ]]; then
    echo_info "Closed to everyone but $user in /home/$user: ${closed//$'\n'/, }"
fi
if [[ -s $errors ]]; then
    echo_warn "Some configs in /home/$user stay readable by others: $(tr '\n' ' ' < "$errors")"
fi
rm -f "$errors"

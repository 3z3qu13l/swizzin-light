#!/bin/bash
# Ensures that dependencies are installed and corrects them if that is not the case.

# non-free, for rar and unrar (ruTorrent's file manager)
list=/etc/apt/sources.list.d/debian.sources
if [[ -f $list ]]; then
    lines='^Components:'
else
    list=/etc/apt/sources.list
    # Debian's own suites, on whatever mirror, with main anywhere after them
    lines="^deb[[:space:]].*[[:space:]]($(_os_codename)|stable|oldstable)(-(security|updates|backports))?[[:space:]](.*[[:space:]])?main([[:space:]]|\$)"
fi
if [[ -f $list ]]; then
    # next to the list: mv then renames on the same disk, where /tmp may be a tmpfs. apt skips .save files silently
    tmp=$(mktemp --suffix=.save "$list.XXXXXX") || exit 1
    # whole words: non-free-firmware is not non-free
    if sed -E "/$lines/ {/[[:space:]]non-free([[:space:]]|\$)/! s/\$/ non-free/}" "$list" > "$tmp" && ! cmp -s "$list" "$tmp"; then
        # the file's own mode, not mktemp's 600; mv: a full disk cannot leave it empty
        chmod --reference="$list" "$tmp" && mv "$tmp" "$list"
        apt_update
    fi
    rm -f "$tmp"
fi

# required GLOBAL SWIZZIN dependencies (NOT application specific ones)
dependencies=(whiptail git sudo curl ca-certificates rsyslog fail2ban openssl acl vnstat build-essential jq python3 iproute2 gnupg cracklib-runtime unzip ccze cron logrotate)

apt_install "${dependencies[@]}"
# for fail2ban's bans and the local firewall. Masked: its own unit, started, would load /etc/nftables.conf, which flushes every
# table
command -v nft > /dev/null || apt_install_masked nftables -- nftables

# box writes to /root/logs at every command, and each box test leaves a file there
install -m 644 /etc/swizzin/sources/logrotate.conf /etc/logrotate.d/swizzin

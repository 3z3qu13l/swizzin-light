#!/bin/bash

rc=0
if [ -f /install/.rutorrent.lock ]; then
    cqbdir="/srv/rutorrent/plugins/theme/themes/club-QuickBox"
    #shellcheck source=sources/functions/rutorrent
    . /etc/swizzin/sources/functions/rutorrent
    #shellcheck source=sources/functions/php
    . /etc/swizzin/sources/functions/php
    # also after a PHP version change. What a step refuses is said, and tried again at the next box update
    rutorrent_user_config && rutorrent_setup || rc=1
    rutorrent_plugins_update || rc=1

    if [[ -d $cqbdir ]]; then
        latest=$(git ls-remote "$rutorrent_cqb_url" refs/heads/main 2>> "$log" | cut -f 1)
        # a copy without .git would make git answer for /srv/rutorrent
        if [[ -n $latest && ! (-d $cqbdir/.git && $(git -C "$cqbdir" rev-parse HEAD) == "$latest") ]]; then
            echo_progress_start "Updating rutorrent theme"
            rutorrent_club_quickbox && echo_progress_done
        fi
    fi

    if [[ -d /srv/rutorrent/plugins/geoip ]] && [[ ! -f $rutorrent_geoip_unit.timer || ! -d /srv/rutorrent/plugins/geoip-dbip ]]; then
        # its database or geoip-dbip could not be installed
        rutorrent_plugin_confs
        if rutorrent_geoip_wanted; then
            rutorrent_geoip_setup
            rutorrent_php_restart
        fi
    elif [[ -f $rutorrent_geoip_unit.service ]]; then
        rutorrent_geoip_setup
    fi
    # the geoip plugin keeps the comments users write on peers in an SQLite file. The package of the PHP swizzin
    # runs: php-sqlite3 follows the distribution's default PHP, which a second PHP from another repository is not
    phpv=$(php_service_version)
    if [[ -d /srv/rutorrent/plugins/geoip ]] && ! check_installed "php${phpv}-sqlite3"; then
        echo_progress_start "Installing PHP's SQLite module for ruTorrent's peer comments"
        apt_install "php${phpv}-sqlite3"
        rutorrent_php_restart
        echo_progress_done
    fi
fi
exit "$rc"

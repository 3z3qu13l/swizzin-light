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

    # Only a clone of its own: a copy without .git would make git act on /srv/rutorrent itself.
    if [[ -d $cqbdir/.git && $(git -C "$cqbdir" config --get remote.origin.url) == "$rutorrent_cqb_url" ]]; then
        if git -C "$cqbdir" fetch >> "$log" 2>&1 &&
            [[ ! $(git -C "$cqbdir" rev-parse HEAD) == $(git -C "$cqbdir" rev-parse '@{u}') ]]; then
            echo_progress_start "Updating rutorrent theme"
            # not a pull: a shallow clone cannot merge once the fork's branch is rewritten
            git -C "$cqbdir" reset --hard '@{u}' >> "$log" 2>&1
            echo_progress_done
        fi
    elif [[ -d $cqbdir ]] && rm -rf "${cqbdir}.new" && rutorrent_cqb_clone "${cqbdir}.new"; then
        # the copy kept by swizzin while GitHub was unavailable: switch to the clone of its fork
        echo_progress_start "Updating rutorrent theme from GitHub"
        rm -rf "${cqbdir}.old" && mv "$cqbdir" "${cqbdir}.old" && mv "${cqbdir}.new" "$cqbdir" && rm -rf "${cqbdir}.old"
        echo_progress_done
    else
        rm -rf "${cqbdir}.new"
    fi

    if [[ -d /srv/rutorrent/plugins/geoip ]] && [[ ! -f /etc/systemd/system/swizzin-rutorrent-geoip.timer || ! -d /srv/rutorrent/plugins/geoip-dbip ]]; then
        # its database or geoip-dbip could not be installed
        rutorrent_plugin_confs
        if rutorrent_geoip_wanted; then
            rutorrent_geoip_setup
            rutorrent_php_restart
        fi
    elif [[ -f /etc/systemd/system/swizzin-rutorrent-geoip.service ]] && ! cmp -s /etc/swizzin/scripts/rutorrent-geoip "$RUTORRENT_GEOIP_BIN"; then
        # the unit runs a copy of the script, out of the homes it hides: a newer script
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

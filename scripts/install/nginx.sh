#!/bin/bash
# nginx installer
# Author: liara
# Copyright (C) 2017 Swizzin
# Licensed under GNU General Public License v3.0 GPL-3 (in short)
#
#   You may copy, distribute and modify the software as long as you track
#   changes/dates in source files. Any modifications to our software
#   including (via compiler) GPL-licensed code must also be made available
#   under the GPL along with build & install instructions.
#

if [[ -n $(pidof apache2) ]]; then
    if [[ -z $apache2 ]]; then
        if (whiptail --title "apache2 conflict" --yesno --yes-button "Purge it!" --no-button "Disable it" "WARNING: The installer has detected that apache2 is already installed. To continue, the installer must either purge apache2 or disable it." 8 78); then
            apache2=purge
        else
            apache2=disable
        fi
    fi
    if [[ $apache2 == "purge" ]]; then
        echo_progress_start "Purging apache2"
        systemctl disable apache2 >> /dev/null 2>&1
        systemctl stop apache2
        apt_remove --purge apache2
        echo_progress_done "Apache purged"
    elif [[ $apache2 == "disable" ]]; then
        echo_progress_start "Disabling apache2"
        systemctl disable apache2 >> /dev/null 2>&1
        systemctl stop apache2
        echo_progress_done "Apache disabled"
    fi
fi

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx

APT=(nginx libnginx-mod-http-fancyindex ssl-cert php-fpm php-cli php-xml php-curl php-xmlrpc php-mbstring php-opcache php-zip)
# for box remove: PHP stays on a server that had it before
apt_record_added nginx/packages php-common
apt_install "${APT[@]}"

mkdir -p /srv
#shellcheck source=sources/functions/php
. /etc/swizzin/sources/functions/php
cd /etc/php || exit 1
phpv=$(find . -mindepth 1 -maxdepth 1 -type d -printf '%f\n')
echo_progress_start "Making adjustments to PHP"
for version in $phpv; do
    php_fpm_settings "$version"
    [[ -f /etc/php/$version/mods-available/opcache.ini ]] && phpenmod -v "$version" opcache
done
echo_progress_done "PHP config modified"

if [[ ! -f /etc/nginx/modules-enabled/50-mod-http-fancyindex.conf ]]; then
    mkdir -p /etc/nginx/modules-enabled/
    ln -s /usr/share/nginx/modules-available/mod-http-fancyindex.conf /etc/nginx/modules-enabled/50-mod-http-fancyindex.conf
fi

rm -rf /etc/nginx/sites-enabled/default

echo_progress_start "Creating default nginx site config and certificates"
nginx_base_conf
nginx_gzip_conf
echo_progress_done "Config installed"

echo_progress_start "Installing fancyindex"
#shellcheck source=sources/functions/fancyindex
. /etc/swizzin/sources/functions/fancyindex
download_theme
cat_config

echo_progress_done "Fancyindex installed"

nginx_unit_restart
if ! nginx_config_ok; then
    echo_error "nginx refused its config (above): fix it, then run box install nginx again"
    exit 1
fi
echo_progress_start "Restarting nginx"
# several tries within a minute, a port still taken, reach its start limit (nginx_unit_restart)
systemctl reset-failed nginx 2> /dev/null
if ! systemctl restart nginx >> "$log" 2>&1; then
    echo_error "nginx does not start (journalctl -u nginx), is another program on port 80 or 443? Then run box install nginx again"
    exit 1
fi
echo_progress_done "Nginx restarted"

restart_php_fpm
nginx_f2b_jail_write

echo_success "Nginx installed"
touch /install/.nginx.lock

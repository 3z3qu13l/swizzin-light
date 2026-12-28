#!/bin/bash
# nginx removal, last: every app is served by it
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/letsencrypt
. /etc/swizzin/sources/functions/letsencrypt
#shellcheck source=sources/functions/rutorrent
. /etc/swizzin/sources/functions/rutorrent

others=$(_get_installed_apps | grep -vx nginx)
if [[ -n $others ]]; then
    echo_error "nginx stays, the other apps need it: ${others//$'\n'/ }. Remove them first, or use box uninstall"
    exit 1
fi
# left by an install that failed, without its lock: a later nginx would serve it as plain files
if [[ -d /srv/rutorrent ]]; then
    if ! rutorrent_keep_profiles; then
        echo_error "Could not move the ruTorrent settings to ${rutorrent_kept} (full disk? see $log): nginx was not removed"
        exit 1
    fi
    rutorrent_teardown
fi
# nginx_hsts: browsers keep to HTTPS for this name long after nginx is gone
hsts_host=
if grep -qsE '^\s*add_header Strict-Transport-Security ' /etc/nginx/sites-enabled/default; then hsts_host=$(nginx_main_host); fi
# apt and this script delete the whole folders, with the sites, certificates and PHP settings the admin added: a copy
# stays, and nothing goes without it. A folder of its own each time: an earlier copy may still be there
nginx_saved=$(mktemp -d "/root/nginx-saved-$(date +%Y%m%d)-XXXXXX") && tmp_cleanup_add "$nginx_saved" || exit 1
for d in /etc/nginx /etc/php; do
    # a second run after one that was cut: what it deleted is in the first copy
    [[ -d $d ]] || continue
    if ! cp -a "$d" "$nginx_saved/" 2>> "$log"; then
        echo_error "Could not copy ${d} to ${nginx_saved} (full disk? see $log): nginx was not removed"
        exit 1
    fi
done
# before apt, which ends this script when it fails: the copy may then be the only one left
if [[ -n $(ls -A "$nginx_saved") ]]; then
    tmp_cleanup_keep "$nginx_saved"
    echo_info "The sites, certificates and PHP settings of the server, yours included, are copied to ${nginx_saved} (delete it if you do not need them)"
fi
# ssl-cert stays: cups and postgresql-common depend on it, vsftpd uses its certificate, and apt would remove
# what depends on it
nginx_dependants=$(apt_dependants nginx libnginx-mod-http-fancyindex | grep -vE '^(nginx|libnginx-mod-|python3-certbot-nginx$)')
[[ -n $nginx_dependants ]] && echo_warn "Removing nginx also removes: ${nginx_dependants//$'\n'/ }"
apt_remove nginx libnginx-mod-http-fancyindex
# from here on a refusal of apt (a broken or pinned package) stops nothing: nginx is gone. In a subshell, which apt_remove
# ends when it fails
(apt_remove --purge 'nginx-*') || echo_warn "apt did not delete the settings of nginx's packages (see $log): run apt-get purge 'nginx-*' before box install nginx, or nginx comes back without its nginx.conf"
# not before apt agreed to remove it: a removal it refuses would leave every site down
systemctl stop -q nginx 2> /dev/null
# apt would also remove every package that depends on PHP (php-common is under all of them); pkg-php-tools and
# dh-php come with php-dev, a recommends of it
php_dependants=$(apt_dependants php-common | grep -vE '^(php([0-9.]+)?(-|$)|pkg-php-tools$|dh-php$)')
if recorded=$(swizdb get nginx/packages 2> /dev/null) && [[ " $recorded " != *" php-common "* ]]; then
    echo_warn "PHP stays: the server had it before nginx"
elif [[ -n $php_dependants ]]; then
    echo_warn "PHP stays, removing it would also remove: ${php_dependants//$'\n'/ }"
elif ! (
    apt_remove php php-cli php-fpm php-dev php-xml php-curl php-xmlrpc php-json php-opcache
    apt_remove --purge 'php-*'
); then
    echo_warn "apt could not remove PHP (see $log): it stays, with /etc/php. Once apt works again: apt-get purge 'php*'"
else
    # the modules removed before without a purge: installed again, they would not write their settings
    # deleted here, and PHP would not load them
    mapfile -t php_left < <(dpkg-query -W -f='${db:Status-Status} ${Package}\n' 'php*' 2> /dev/null | awk '$1 == "config-files" {print $2}')
    ((${#php_left[@]})) && dpkg --purge "${php_left[@]}" >> "$log" 2>&1
    rm -rf /etc/php
    swizdb clear nginx/packages > /dev/null 2>&1
fi

rm -rf /etc/nginx
# acme.sh would go on renewing into /etc/nginx/ssl and fail each time. After the apt removal, which can stop this
# script with nginx still there. box install letsencrypt after box install nginx asks for the certificate again
le_uninstall
rm -f "$nginx_restart_dropin"
nginx_f2b_jail_remove
rmdir --ignore-fail-on-non-empty "${nginx_restart_dropin%/*}" 2> /dev/null
systemctl daemon-reload
rm_if_exists "/srv/fancyindex/flat-theme"
rmdir --ignore-fail-on-non-empty /srv/fancyindex 2> /dev/null

if [[ -n $hsts_host ]]; then
    echo_warn "Browsers that opened https://${hsts_host} only use HTTPS for that name, on every port, for 6 months after their last visit"
fi
rm /install/.nginx.lock

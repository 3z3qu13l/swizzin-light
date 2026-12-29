#!/bin/bash
# A script to reset your nginx configs to the latest versions "upgrading" nginx
# Beware, this script *will* overwrite any personal modifications you have made.
# Author: liara
# no-rollback: nginx is the distribution's package, and each config is checked, the former one put back when nginx refuses it

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/letsencrypt
. /etc/swizzin/sources/functions/letsencrypt
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx

hostname=$(nginx_main_host)

#shellcheck source=sources/functions/fancyindex
. /etc/swizzin/sources/functions/fancyindex
# the snippet points to the theme: install it first if box update could not. The snippet is written
# even without it (the download locations include it)
[[ -f /srv/fancyindex/flat-theme/header.html ]] || download_theme

site=/etc/nginx/sites-enabled/default
snippets=(/etc/nginx/snippets/{ssl-params,proxy-app,fancyindex}.conf)
# _main_site: writes the main site again, with its host name and certificate, and the snippets
function _main_site() {
    local file
    nginx_base_conf
    cat_config
    if [[ $hostname != _ ]]; then
        sed -i "s/server_name _;/server_name $hostname;/g" "$site" || return 1
        # a failed Let's Encrypt request leaves the domain without certificate: keep the snakeoil one
        if le_cert_ready "$hostname"; then
            le_site_cert "$hostname" || return 1
        fi
    fi
    # cut by a full disk: nginx accepts an empty file
    [[ $(tail -n 1 "$site") == "}" ]] || return 1
    for file in "${snippets[@]}"; do [[ -s $file ]] || return 1; done
}
# a lost SSH session or a Ctrl-C would leave the server without its main site
trap '' INT HUP TERM
nginx_edit_confs "the main site" "$site" "${snippets[@]}" "$nginx_login_zone_conf" -- _main_site || exit 1
nginx_confs_note "${nginx_base_confs[@]}"
trap - INT HUP TERM

# each script rewrites its app's config in place, and puts the previous one back when nginx refuses the new one
# (nginx_app_conf); no script reloads nginx meanwhile
export SWIZZIN_NGINX_BATCH=1
refused=()
for script in /etc/swizzin/scripts/nginx/*.sh; do
    app=$(basename "$script" .sh)
    [[ -f /install/.$app.lock ]] || continue
    echo_progress_start "Reinstalling nginx config for $app"
    bash "$script" || refused+=("$app")
    echo_progress_done
done
# checked once every app's config is back
nginx_gzip_conf
# rewritten with the default site: the certificates checked there would no longer renew
if grep -qsF "Le_Webroot='${le_webroot}'" /root/.acme.sh/*/*.conf; then le_webroot_add; fi

# the reload keeps the former config when this one is wrong, and the package upgrade restarts nginx: checked first
nginx_config_ok || {
    echo_error "The nginx config is invalid, nginx was not reloaded and will not start again until it is fixed"
    exit 1
}
systemctl reload nginx
# the rules of the apps' local ports
#shellcheck source=sources/functions/localguard
. /etc/swizzin/sources/functions/localguard
local_guard_update
# last: it ends this script when apt fails, and the configs are in use by then
apt_install --only-upgrade nginx
if ((${#refused[@]})); then
    echo_error "nginx is upgraded, but these apps keep their former config (above): ${refused[*]}"
    exit 1
fi
echo_success "nginx upgraded, its configs written again"

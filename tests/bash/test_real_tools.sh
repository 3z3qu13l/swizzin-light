#!/bin/bash
# What swizzin writes for all its apps, read by the real nginx, nft and systemd: the other tests stand in for them. And which
# nginx confs box update finds out of date (nginx_confs_stale)
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

for tool in nginx nft systemd-analyze openssl; do
    command -v "$tool" >/dev/null || check "$tool is installed: apt install nginx libnginx-mod-http-fancyindex nftables systemd openssl" yes no
done
[[ $fails == 0 ]] || exit 1

# the real one would act on this machine
systemctl() { [[ $* != *is-active* || $* == *-q* ]]; }
export -f systemctl

# nginx as its package leaves it (run.sh), its certificate, and the settings of the apps
cp -a /etc/nginx.package/. /etc/nginx/
rm -rf /etc/nginx/{apps,conf.d,sites-enabled}/*
mkdir -p /etc/nginx/ssl/test.example /etc/ssl/private /etc/jellyfin
openssl req -x509 -newkey rsa:2048 -nodes -days 90 -subj /CN=test.example -keyout /etc/nginx/ssl/test.example/key.pem \
    -out /etc/nginx/ssl/test.example/fullchain.pem 2>/dev/null
cp /etc/nginx/ssl/test.example/key.pem /etc/ssl/private/ssl-cert-snakeoil.key
cp /etc/nginx/ssl/test.example/fullchain.pem /etc/ssl/certs/ssl-cert-snakeoil.pem
echo "master1:x" >/etc/htpasswd
echo 'proxy_set_header X-Swizdash-Token "x";' >/etc/nginx/swizdash-token.conf
_as_user master1 mkdir -p /home/master1/.config/{qBittorrent,filebrowserquantum}
printf '[Preferences]\nWebUI\\Port=10500\n' | _as_user master1 tee /home/master1/.config/qBittorrent/qBittorrent.conf >/dev/null
fbq=/home/master1/.config/filebrowserquantum/config.yaml
printf 'http:\n  port: 10600\n  baseURL: /filebrowserquantum/\n' | _as_user master1 tee "$fbq" >/dev/null
id jellyfin >/dev/null 2>&1 || useradd --system jellyfin
printf '%s\n' '<NetworkConfiguration>' '  <BaseUrl />' '  <LocalNetworkAddresses />' '  <KnownProxies />' '</NetworkConfiguration>' >/etc/jellyfin/network.xml
chown -R jellyfin: /etc/jellyfin
touch /install/.{nginx,rutorrent,qbittorrent,filebrowserquantum,jellyfin,swizdash}.lock

# shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx
# shellcheck source=sources/functions/localguard
. /etc/swizzin/sources/functions/localguard
# shellcheck source=sources/functions/rutorrent
. /etc/swizzin/sources/functions/rutorrent
for file in php fancyindex letsencrypt firststart rtorrent qbittorrent filebrowserquantum swizdash wireguard; do
    # shellcheck source=/dev/null
    . "/etc/swizzin/sources/functions/$file"
done
apps=/etc/nginx/apps
# what nginx -t says besides that all is well: a directive that is about to go is only a warning
said() { nginx -t 2>&1 | grep -v 'syntax is ok$\|test is successful$'; }

nginx_base_conf
cat_config
nginx_confs_note "${nginx_base_confs[@]}"
nginx_gzip_conf
check "nginx takes the main site" "" "$(said)"
for app in qbittorrent filebrowserquantum jellyfin swizdash; do
    check_rc "nginx takes the conf of $app" 0 bash "/etc/swizzin/scripts/nginx/$app.sh"
done
check_rc "nginx takes ruTorrent's conf" 0 rutorrent_nginx_config
check "without a warning, all together" "" "$(said)"
check "every app has one" "filebrowserquantum jellyfin qbittorrent qbtindex rindex rutorrent swizdash" \
    "$(cd /etc/nginx && basename -s .conf apps/* sites-enabled/swizdash | sort | paste -sd ' ')"
check_rc "a conf with a mistake is refused" 1 nginx_app_conf "$apps/one.conf" App <<<"location /one { limit_reqs on; }"

# what box install letsencrypt does to the main site
sed -i 's/server_name _;/server_name test.example;/' /etc/nginx/sites-enabled/default
le_site_cert test.example
le_webroot_add >/dev/null 2>&1
check "nginx takes the main site with a host name and its certificate" " 1 1" \
    "$(said) $(grep -c Strict-Transport /etc/nginx/sites-enabled/default) $(grep -c acme-challenge /etc/nginx/sites-enabled/default)"

# box update: stale: what nginx_confs_stale names, and whether it left the confs, their links and swizdash's port alone
state() {
    find /etc/nginx /etc/jellyfin -printf '%p %l\n' -type f -exec sha256sum {} \; | sort
    swizdb get swizdash/nginx-port
}
stale() {
    local before
    before=$(state)
    nginx_confs_stale | paste -sd ,
    [[ $before == "$(state)" ]] || echo "something changed"
}
check "confs just written are up to date" "" "$(stale)"
sed -i 's/auth_basic off;/&\n    deny 192.0.2.1;/' "$apps/jellyfin.conf"
sed -i 's/client_max_body_size 40M;/client_max_body_size 80M;/' /etc/nginx/sites-enabled/default
rm /etc/nginx/modules-enabled/50-mod-http-fancyindex.conf "$apps/rindex.conf"
check "so are those only the admin changed or deleted" "" "$(stale)"
site=/etc/nginx/sites-enabled/swizdash
port=$(swizdb get swizdash/nginx-port)
for listen in "10.8.0.1:9443" "[::]:9443" "9443"; do
    sed -i -e "0,/listen .*/s//listen $listen ssl;/" -e '/listen \[::\]:'"$port"'/d' "$site"
    check "swizdash moved by the admin to $listen, its port read there" " 9443" "$(stale) $(nginx_conf_port "$site")"
done
# the module of the listings, or nginx refuses the whole config
cat_config
_download_listing_conf rindex rtorrent.downloads torrents/rtorrent
rm "$site"
check "its site deleted: no other port is taken for it" "" "$(stale)"
bash /etc/swizzin/scripts/nginx/swizdash.sh
check "it comes back on the port it had" "$port" "$(nginx_conf_port "$site")"
mv /etc/nginx/swizdash-token.conf /root/token
check "without its token, which nothing here makes again: named" swizdash "$(stale)"
mv /root/token /etc/nginx/swizdash-token.conf
_as_user master1 sed -i 's/10600/10601/' "$fbq"
check "an app moved to another port is not" "FileBrowser Quantum" "$(stale)"
_as_user master1 sed -i 's/10601/10600/' "$fbq"
# as a former version left them, on a server that has no checksum yet
rm -rf /var/lib/swizzin/db/nginx-conf
sed -i '/limit_req/d' "$apps/filebrowserquantum.conf"
sed -i '/Content-Security-Policy/d' "$apps/rindex.conf"
sed -i '/ssl_session_tickets/d' /etc/nginx/snippets/ssl-params.conf
check "confs of a former version are named" "the main site,the TLS settings,FileBrowser Quantum,Jellyfin,/rtorrent.downloads" "$(stale)"
check "again the next time" "the main site,the TLS settings,FileBrowser Quantum,Jellyfin,/rtorrent.downloads" "$(stale)"
SWIZZIN_NGINX_BATCH=1 bash /etc/swizzin/scripts/nginx/filebrowserquantum.sh
check "until they are written" "the main site,the TLS settings,Jellyfin,/rtorrent.downloads" "$(stale)"
_as_user master1 sed -i 's/port: .*/port: none/' "$fbq"
check "one that cannot be written is named too" "the main site,the TLS settings,filebrowserquantum,Jellyfin,/rtorrent.downloads" "$(stale)"
_as_user master1 sed -i 's/port: .*/port: 10600/' "$fbq"

check_rc "nft takes the rules of the apps' local ports" 0 local_guard_update
check "for each of them" "8096 8920 10500 10600" "$(grep -oP 'dport \K[0-9]+(?= reject)' "$local_guard_file" | sort -n | paste -sd ' ')"
check_rc "nft takes the rules of the VPN" 0 nft -c -f - <<<"$(_wireguard_rules)"
nft() { :; }
firststart_guard jellyfin 8096 8920
unset -f nft
rules=(/var/lib/swizzin/*firststart*.nft)
check_rc "nft takes the rules of a first start" 0 nft -c -f "${rules[0]}"
check_rc "rules with a mistake are refused" 1 nft -c -f - <<<"table inet x { chain y { tcp dport none; } }"

dir=/etc/systemd/system
unit_write rtorrent@ "$(rtorrent_unit)"
unit_write qbittorrent@ "$(qbittorrent_unit)"
unit_write filebrowserquantum "$(filebrowserquantum_unit)"
swizdash_units
_rutorrent_php_socket >"$rutorrent_unit.socket"
_rutorrent_php_service >"$rutorrent_unit.service"
_rutorrent_geoip_service >"$rutorrent_geoip_unit.service"
_rutorrent_geoip_timer >"$rutorrent_geoip_unit.timer"
# verify <file>: what systemd says of it. Not that the programs are missing, nor of the units of this machine it reads with it
verify() {
    [[ -s $1 ]] || echo missing
    systemd-analyze verify --man=no "$1" 2>&1 | grep -F "${1##*/}" | grep -v 'is not executable: No such file'
}
for file in "$dir"/{rtorrent@,qbittorrent@,filebrowserquantum,swizdash,swizzin-rutorrent@,swizzin-rutorrent-geoip,swizzin-local-guard}.service \
    "$dir"/{swizdash,swizzin-rutorrent@}.socket "$dir/swizzin-rutorrent-geoip.timer"; do
    check "systemd takes ${file##*/}" "" "$(verify "$file")"
done
sed -i 's/^PrivateTmp=.*/PrivateTemp=yes/' "$dir/filebrowserquantum.service"
check "a mistake in one is seen" 1 "$(verify "$dir/filebrowserquantum.service" | grep -c PrivateTemp)"

# the tests that follow share this /etc
rm -rf /etc/nginx /install/.*.lock /var/lib/swizzin/db/nginx-conf /etc/jellyfin
mkdir -p /etc/nginx/{apps,sites-enabled,conf.d}

exit "$fails"

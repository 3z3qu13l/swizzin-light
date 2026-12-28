#!/bin/bash
# nginx setup for qbittorrent
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx
#shellcheck source=sources/functions/qbittorrent
. /etc/swizzin/sources/functions/qbittorrent

port=$(qbittorrent_webui_setting "$(_get_master_username)" Port)
# the user can edit their config: only a port number goes into nginx
if ! _valid_port "$port" || _port_elsewhere qbittorrent "$port"; then
    echo_error "qBittorrent has no valid WebUI port, or another app's: its nginx config is not written"
    exit 1
fi

_download_listing_conf qbtindex qbittorrent.downloads torrents/qbittorrent

nginx_app_conf /etc/nginx/apps/qbittorrent.conf "qBittorrent" << QBTN || exit 1
location /qbt {
    return 301 /qbittorrent/;
}

location /qbittorrent/ {
    proxy_pass              http://127.0.0.1:${port};
    proxy_http_version      1.1;
    # qBittorrent accepts Basic auth: do not forward the site password to it
    proxy_set_header        Authorization           "";
    proxy_set_header        X-Forwarded-Host        \$http_host;
    proxy_set_header        X-Forwarded-For         \$remote_addr;
    auth_basic "What's the password?";

    auth_basic_user_file /etc/htpasswd;
    rewrite ^/qbittorrent/(.*) /\$1 break;
    proxy_cookie_path / "/qbittorrent/; Secure";
}
QBTN

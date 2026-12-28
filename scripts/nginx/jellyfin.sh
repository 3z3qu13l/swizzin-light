#!/usr/bin/env bash
#
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx
#shellcheck source=sources/functions/jellyfin
. /etc/swizzin/sources/functions/jellyfin
# as the folder's owner (jellyfin since the install chowns it): root would follow a link planted there
owner=$(stat -c %U /etc/jellyfin)
# nginx, on 127.0.0.1, is a known proxy: else Jellyfin ignores X-Forwarded-For and takes every client for a local one.
# Added to the admin's own proxies, if any
edit=(sed -z -e 's|<LocalNetworkAddresses />|<LocalNetworkAddresses>\n    <string>127.0.0.1</string>\n  </LocalNetworkAddresses>|g' -e 's#<BaseUrl />#<BaseUrl>/jellyfin</BaseUrl>#g'
    -e 's|<KnownProxies />|<KnownProxies>\n    <string>127.0.0.1</string>\n  </KnownProxies>|'
    -e '/<string>127\.0\.0\.1<\/string>\s*\(<string>[^<]*<\/string>\s*\)*<\/KnownProxies>/! s|<KnownProxies>|<KnownProxies>\n    <string>127.0.0.1</string>|')
{
    read -r port
    read -r port_https
} < <(jellyfin_ports)
# plain HTTP inside this server: a video is not encrypted twice. Jellyfin only sends plain HTTP to its HTTPS port when no
# proxy it knows says that the visitor came over HTTPS
upstream=http://127.0.0.1:${port}
nginx_rewrite_stopped jellyfin "$owner" "$jellyfin_xml" "Could not set Jellyfin's address, base URL and known proxy" "${edit[@]}" &&
    # a network.xml edited by hand may have no list to add it to: it would then send plain HTTP to its own HTTPS port
    _as_user "$owner" grep -qzP '<KnownProxies>(\s*<string>[^<]*</string>)*\s*<string>127\.0\.0\.1</string>' "$jellyfin_xml" ||
    upstream=https://127.0.0.1:${port_https}
# without an address it listens on all of them, without nginx's limit on password tries
if ! _as_user "$owner" grep -qzP '<LocalNetworkAddresses>\s*<string>' "$jellyfin_xml"; then
    echo_error "Jellyfin would answer the network without nginx: no address could be set in ${jellyfin_xml} (see $log)"
    exit 1
fi
#
# Create our nginx application conf for jellyfin
nginx_app_conf /etc/nginx/apps/jellyfin.conf "Jellyfin" <<- NGINXCONF || exit 1
	location /jellyfin {
		proxy_pass ${upstream};
		include /etc/nginx/snippets/proxy-app.conf;
		# Jellyfin's own, not the site password (nginx_login_zone)
		proxy_set_header Authorization \$swizzin_authorization;
		proxy_redirect off;
		auth_basic off;
		$(nginx_error_quiet)

		# Jellyfin's own login, which locks no account by default, and password reset. It also takes them with a trailing
		# slash, and after /emby or /mediabrowser
		location ~* ^/jellyfin/(.*/)?users/(authenticatebyname|[^/]+/authenticate|forgotpassword) {
			$(nginx_login_limit)
			proxy_pass ${upstream};
		}
	}
NGINXCONF

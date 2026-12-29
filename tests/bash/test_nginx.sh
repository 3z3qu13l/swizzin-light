#!/bin/bash
# sources/functions/nginx: what the apps' nginx scripts print and set up
# shellcheck disable=SC2016,SC2329 # nginx's variables and commands for eval, as text; the commands it stands in for are
# called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx

site=/etc/nginx/sites-enabled/default
rm -f "$site"
check "no main site" _ "$(nginx_main_host)"
printf 'server {\n  server_name _;\n}\n' >"$site"
check "a main site without a name" _ "$(nginx_main_host)"
printf 'server {\n  server_name example.com;\n  return 301 https://$host;\n}\nserver {\n  server_name other;\n}\n' >"$site"
check "the first name" example.com "$(nginx_main_host)"

nginx_http2_directive() { true; }
check_rc "a main site without a certificate has no head to give" 1 nginx_ssl_server_head 10500
printf '  ssl_certificate /etc/ssl/a.pem;\n  ssl_certificate_key /etc/ssl/a.key;\n' >>"$site"
check "its certificate and its key" "/etc/ssl/a.pem /etc/ssl/a.key" "$(nginx_main_setting ssl_certificate) $(nginx_main_setting ssl_certificate_key)"
check "swizdash's server block, on the port given" "listen 10500 ssl;" "$(nginx_ssl_server_head 10500 | sed -n '1s/^ *//p')"

systemctl() { :; }
check_rc "a conf nginx refuses ends the install" 1 eval '(nginx_app_setup none None; exit 0)'

rm -f "$dbdir/swizdash/nginx-port"
check "the port of the site file" 8444 "$(nginx_own_port swizdash 8444)"
check "kept with the data once that file is gone" 8444 "$(swizdb get swizdash/nginx-port)"

mkdir -p /etc/fail2ban/{jail,filter,action}.d
# banned <port of SSH>...: the ports a wrong site password closes
banned() {
    local ssh=("$@")
    ssh_ports() { printf '%s\n' "${ssh[@]}"; }
    nginx_f2b_jail_write >/dev/null 2>&1
    sed -n 's/^port = http,https,8444,\{0,1\}//p' "$nginx_f2b_jail" | head -n 1
}
check "the apps' ports, SSH's elsewhere" 10001:32001 "$(banned 22)"
check "never SSH's, however many" 10001:14999,15001:19999,20001:32001 "$(banned 22 15000 20000)"
check "at the start of them, then at the end" "10002:32001 10001:32000" "$(banned 10001) $(banned 32001)"
rm -f "$nginx_f2b_jail" "$nginx_f2b_filter"

nginx_proxy_app_snippet
check "the proxy snippet" 1 "$(grep -c 'proxy_set_header Host $http_host;' /etc/nginx/snippets/proxy-app.conf)"

exit "$fails"

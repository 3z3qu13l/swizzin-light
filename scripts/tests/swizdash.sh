#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx
#shellcheck source=sources/functions/swizdash
. /etc/swizzin/sources/functions/swizdash

# socket-activated: the service itself only starts on the first request
check_service "swizdash.socket" || BAD=true
# nginx asks for the site password before it passes anything on: asked on its socket, as nginx does
echo_log_only "Checking that swizdash answers"
_swizdash_answers 15 || {
    echo_warn "swizdash does not answer on its socket (journalctl -u swizdash)"
    BAD=true
}
# nginx/swizdash.sh picks another port when 8444 is taken
conf=/etc/nginx/sites-enabled/swizdash
if [[ -f $conf ]]; then
    port=$(nginx_conf_port "$conf")
    check_port "$port" || BAD=true
    check_nginx_auth "https://127.0.0.1:${port}/" || BAD=true
else
    echo_warn "swizdash has no nginx config: run bash /etc/swizzin/scripts/nginx/swizdash.sh, then systemctl reload nginx"
    BAD=true
fi

evaluate_bad "swizdash"

#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/jellyfin
. /etc/swizzin/sources/functions/jellyfin

check_service "jellyfin" || BAD=true
check_port "$(jellyfin_ports | tail -n 1)" || BAD=true
# its own login is the only one, nginx asks none. Answered without one only while its first-run wizard is open. Its
# certificate is self-signed
check_login_asked "Jellyfin" "$(_jellyfin_api)/System/Info" 401 -k || BAD=true
check_nginx --open "jellyfin" || BAD=true
for port in $(jellyfin_ports); do check_local_guard "Jellyfin" "$port" || BAD=true; done
check_login_limit "Jellyfin" jellyfin/Users/AuthenticateByName{,/} jellyfin/emby/Users/AuthenticateByName jellyfin/Users/0/Authenticate jellyfin/Users/ForgotPassword || BAD=true

evaluate_bad "jellyfin"

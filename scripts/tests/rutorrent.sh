#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests

check_nginx "rutorrent" || BAD="true"

user=$(_get_master_username)
echo_log_only "Checking that ruTorrent reaches rTorrent"
# the page is static: httprpc's totals go through PHP to rTorrent, and answer 500 when either is down.
# Sent as an API client sends it, without Origin or Referer. The password goes to curl on stdin, out of the process list
url=https://127.0.0.1/rutorrent/plugins/httprpc/action.php
if ! _curl_user_config "$user" | curl -sSfk --connect-timeout 10 --max-time 30 -K - -d mode=ttl "$url" -o /dev/null >> "$log" 2>&1; then
    echo_warn "ruTorrent could not log in to or reach rTorrent"
    BAD="true"
# what a page of another site would send: its CSRF check refuses it
elif code=$(_curl_user_config "$user" | curl -sk --connect-timeout 10 --max-time 30 -K - -H 'Origin: https://evil.example' -d mode=ttl "$url" -o /dev/null -w '%{http_code}' 2>> "$log") && [[ $code != 403 ]]; then
    echo_warn "ruTorrent answered $code, not 403, to a request from another site"
    BAD="true"
fi
# who can open its socket runs what they want as the user
if [[ $(systemctl show -p User --value "swizzin-rutorrent@${user}.service") != "$user" ]] || ! systemctl is-active -q "swizzin-rutorrent@${user}.service"; then
    echo_warn "ruTorrent does not run as $user: run box update, then see journalctl -u swizzin-rutorrent@${user}"
    BAD="true"
fi
socket=/run/swizzin-rutorrent/$user.sock
if [[ $(stat -c '%U %a' "$socket" 2>> "$log") != "www-data 600" ]]; then
    echo_warn "$socket is missing or open to more than nginx: run box update"
    BAD="true"
fi

# the settings and tracker logins are there. A file name: the folders answer 403 without that rule too
for folder in conf share; do
    code=$(_curl_user_config "$user" | curl -sk --connect-timeout 10 --max-time 30 -K - "https://127.0.0.1/rutorrent/${folder}/swizzin-test" -o /dev/null -w '%{http_code}' 2>> "$log")
    if [[ $code != 403 ]]; then
        echo_warn "nginx answered $code, not 403, under /rutorrent/${folder}/: the ruTorrent settings may be readable. Run box update"
        BAD="true"
    fi
done

evaluate_bad "rutorrent"

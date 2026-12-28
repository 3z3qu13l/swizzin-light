#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/qbittorrent
. /etc/swizzin/sources/functions/qbittorrent

# qbt_login <url> <who>: 0 when qBittorrent takes who's swizzin login (204), 1 when it refuses it (401), 2 for any other
# answer
qbt_login() {
    local code
    # shellcheck disable=SC2016 # the $ are jq's
    code=$(login_body "$2" '"username=\($u | @uri)&password=\(. | @uri)"' |
        curl -s --connect-timeout 10 --max-time 30 --data-binary @- -o /dev/null -w '%{http_code}' "$1")
    case $code in
        200 | 204) return 0 ;;
        401) return 1 ;;
        403) echo_warn "qBittorrent at $1 bans 127.0.0.1, nginx's address too, after failed logins: restart it, or wait for WebUI\\BanDuration" ;;
        *) ;;
    esac
    echo_log_only "$1 answered $code to a login"
    return 2
}

user=$(_get_master_username)
check_service "qbittorrent@$user" || BAD=true

port=$(qbittorrent_webui_setting "$user" Port)
if _valid_port "$port"; then
    # through its login API, never HTTP auth: _retry_fresh would repeat a refused login until qBittorrent bans 127.0.0.1
    check_port "$port" || BAD=true
    check_local_guard qBittorrent "$port" || BAD=true
    check_own_login qBittorrent qbt_login "http://127.0.0.1:${port}/api/v2/auth/login" "$user" || BAD=true
    # without a session its API answers 403, not counted as a refused login; 200: it lets 127.0.0.1 in with no login
    # (WebUI\LocalHostAuth=false, or an address in WebUI\AuthSubnetWhitelist)
    check_login_asked qBittorrent "http://127.0.0.1:${port}/api/v2/app/version" 403 || BAD=true
else
    echo_warn "No valid qBittorrent web UI port"
    BAD=true
fi

check_nginx "qbittorrent" || BAD=true

evaluate_bad "qbittorrent"

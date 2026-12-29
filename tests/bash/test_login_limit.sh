#!/bin/bash
# sources/functions/nginx: what limits the password tries and keeps the keys out of the log, asked of a real nginx
# shellcheck disable=SC2016 # nginx's variables, as text

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx

if ! command -v nginx >/dev/null; then
    echo "FAIL nginx is not installed: apt install nginx"
    exit 1
fi
nginx_login_zone
dir=$(mktemp -d /opt/nginx.XXXXXX)
chmod 755 "$dir"
cat >"$dir/nginx.conf" <<EOF
pid $dir/pid;
error_log $dir/error.log;
events {}
http {
    include $nginx_login_zone_conf;
    server {
        listen 127.0.0.1:18080;
        access_log $dir/access.log swizzin_access;
        access_log $nginx_refused_log swizzin_refused if=\$swizzin_refused;
        location /login {
            $(nginx_login_limit)
            empty_gif;
        }
        location /filebrowserquantum/ {
            if (\$http_x_answer = 429) { return 429; }
            if (\$http_x_answer = 200) { return 200; }
            return 401;
        }
        location /jellyfin/ {
            if (\$http_x_answer = 200) { return 200; }
            return 401;
        }
        location / {
            add_header X-Passed "\$swizzin_authorization";
            empty_gif;
        }
    }
}
EOF
check_rc "nginx takes the limit" 0 nginx -t -c "$dir/nginx.conf"
nginx -c "$dir/nginx.conf"
# codes <address> <tries>: how many tries from there got each answer
codes() {
    local i
    for ((i = 0; i < $2; i++)); do curl -s --interface "$1" -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18080/login; done |
        sort | uniq -c | awk '{printf "%s%sx%s", (NR > 1 ? " " : ""), $1, $2}'
}
check "one try and a burst of 10, then refused" "11x200 4x429" "$(codes 127.0.0.2 15)"
check "another visitor still tries" "1x200" "$(codes 127.0.0.3 1)"
# passed <Authorization header>: what an app behind it gets
passed() { curl -s -o /dev/null -D - -H "Authorization: $1" http://127.0.0.1:18080/ | tr -d '\r' | sed -n 's/^X-Passed: //p'; }
check "the site password is not passed on" "" "$(passed "Basic $(printf 'user:pass' | base64)")"
check "an app's own token is" "MediaBrowser Token=1" "$(passed "MediaBrowser Token=1")"
curl -s -o /dev/null "http://127.0.0.1:18080/page?apikey=secret"
# refused <path> [<header>...]: how many lines fail2ban counts for that request to FileBrowser Quantum
refused() {
    local path=$1 headers=() header
    shift
    for header in "$@"; do headers+=(-H "$header"); done
    : >"$nginx_refused_log"
    curl -s -o /dev/null "${headers[@]}" "http://127.0.0.1:18080/filebrowserquantum/$path"
    grep -c "GET /filebrowserquantum/$path\"" "$nginx_refused_log"
}
login=api/auth/login
check "a wrong password at its login is counted, and once it answers too many" "1 1" "$(refused "$login" "X-Password: a:b") $(refused "$login" "X-Password: a" "X-Answer: 429")"
check "a right one is not, nor a request without one" "0 0" "$(refused "$login" "X-Password: a" "X-Answer: 200") $(refused "$login")"
check "a session that ended is not" 0 "$(refused api/resources "X-Password: a")"
check "a wrong password of a share is, not a request without one" "1 0" "$(refused public/api/x "X-Share-Password: a") $(refused public/api/x)"
# jellyfin <path> [<curl option>...]: the same for a request to Jellyfin
jellyfin() {
    : >"$nginx_refused_log"
    curl -s -o /dev/null "${@:2}" "http://127.0.0.1:18080/jellyfin/$1"
    wc -l <"$nginx_refused_log"
}
login=Users/AuthenticateByName
check "a wrong password at Jellyfin's login is, however the app writes it" "1 1 1" "$(jellyfin "$login" -d x) $(jellyfin "emby/${login,,}/" -d x) $(jellyfin Users/0/Authenticate -d x)"
check "a right one is not, nor a request that sends none, nor a session that ended" "0 0 0" "$(jellyfin "$login" -d x -H "X-Answer: 200") $(jellyfin "$login") $(jellyfin System/Info -d x)"
nginx -c "$dir/nginx.conf" -s stop
check "a key in an address stays out of the log" "0 1" "$(grep -c secret "$dir/access.log") $(grep -cF '/page?***' "$dir/access.log")"
rm -rf "$dir" "$nginx_login_zone_conf"

exit "$fails"

#!/bin/bash
# sources/functions/qbittorrent and utils: a new password in both forms of its settings, and an app stopped for it that starts
# again, whatever cuts box meanwhile
# shellcheck disable=SC2329 # the command it stands in for is called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/qbittorrent
. /etc/swizzin/sources/functions/qbittorrent

# a unit whose state is a file
systemctl() {
    case "$*" in
    is-active*) cat /root/unit ;;
    *stop*) echo inactive >/root/unit ;;
    *start*) echo active >/root/unit ;;
    *) ;;
    esac
}
export -f systemctl
echo active >/root/unit
conf=/home/master1/.config/qBittorrent/qBittorrent.conf
check_rc "its first settings" 0 qbittorrent_config master1
check "ban after as many refused logins as fail2ban does" "$f2b_maxretry" "$(sed -n 's/^WebUI\\MaxAuthenticationFailCount=//p' "$conf")"
# opens <password>: whether the hash of the settings is its own, made again with its salt
opens() {
    python3 -I - "$1" "$(grep -oP 'ByteArray\(\K[^)]+' "$conf")" <<'EOF'
import base64, hashlib, sys
salt, key = map(base64.b64decode, sys.argv[2].split(":"))
print("yes" if hashlib.pbkdf2_hmac("sha512", sys.argv[1].encode(), salt, 100000, 64) == key else "no")
EOF
}
# shellcheck disable=SC2016 # the password, as text
new='N&w\1 "pa$$"'
for form in '[Preferences]\nWebUI\\Password_PBKDF2="@ByteArray(old)"\nWebUI\\Port=1' '[Preferences]\nDownloads\\X=1\n\n[WebUI]\nPassword_PBKDF2="@ByteArray(old)"\nPort=1'; do
    printf '%b\n' "$form" | _as_user master1 tee "$conf" >/dev/null
    check_rc "a new password" 0 qbittorrent_chpasswd master1 "$new"
    check "opens it, the rest of the settings stay" "yes 1 $(printf '%b\n' "$form" | wc -l)" "$(opens "$new") $(grep -c 'Port=1' "$conf") $(wc -l <"$conf")"
done
check "it runs again" active "$(cat /root/unit)"
echo '[Preferences]' | _as_user master1 tee "$conf" >/dev/null
check_rc "settings without a password to change" 1 qbittorrent_chpasswd master1 "$new"

# box cut once the app is stopped: a lost SSH session, a Ctrl-C, systemd
cat >/root/cut <<'EOF'
. /etc/swizzin/sources/globals.sh
. /etc/swizzin/sources/functions/utils
edit() { touch /root/stopped && sleep 1; }
while_stopped app edit
EOF
for signal in HUP INT TERM; do
    echo active >/root/unit
    rm -f /root/stopped
    # a session of its own, whose processes all get the signal. Python: bash has its background jobs ignore INT
    python3 -I -c 'import os, signal, sys
signal.signal(signal.SIGINT, signal.SIG_DFL)
os.setsid()
os.execvp("bash", ["bash", "/root/cut"])' &
    until [[ -e /root/stopped ]]; do sleep 0.1; done
    kill -"$signal" -- "-$!"
    wait "$!" 2>/dev/null
    sleep 2
    check "$signal while the app is stopped: it starts again" active "$(cat /root/unit)"
done

exit "$fails"

#!/bin/bash
# scripts/box: its lock, held as long as something it started runs, and box chpasswd, which names the apps that keep the old
# password

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

# the lock of this test: /run is the real one
lock=/root/box.lock
box=/root/box
sed "s|/run/swizzin-box.lock|$lock|" /etc/swizzin/scripts/box >"$box"

# an upgrade that ignores the Ctrl-C that ends box, as release_swap does
cat >/root/slow <<'EOF'
trap '' INT HUP TERM
touch /root/started
sleep 3
EOF
# the lines of box that take the lock, on that script
bash -c "$(sed -n "/^            exec bash -c '/,/box-lock/p" "$box" | sed "s/^ *exec bash -c '//;s/' box-lock.*//")" box-lock "$lock" bash /root/slow &
until [[ -e /root/started ]]; do sleep 0.1; done
pkill -KILL -f "^flock .*$lock"
wait
check_rc "box interrupted: what it started still holds the lock" 1 flock -n "$lock" true
# shellcheck disable=SC1090 # the function as box has it
. <(sed -n '/^function _box_lock_holder/,/^}/p' "$box")
check "and is named" "bash, left by a box command that was interrupted" "$(_box_lock_holder "$lock" | cut -d' ' -f3-)"
check_rc "free once it ended" 0 flock -w 20 "$lock" true

mkdir -p /install
SWIZZIN_BOX_LOCK=1 bash "$box" test ../install/ffmpeg >/root/out 2>&1
check "box test takes no path to another script" 1 "$(tr -s '[:space:]' ' ' </root/out | grep -c 'ffmpeg has no test')"

# qBittorrent has no settings to write the password in
touch /install/.qbittorrent.lock
# on one line: the messages are wrapped
out=$(SKIPCRACKLIB=true BOX_PASSWORD=New-pw bash "$box" chpasswd master1 2>&1)
check "a password an app refuses: box fails" 1 "$?"
check "and names the app" 1 "$(tr -s '[:space:]' ' ' <<<"$out" | grep -c 'may still open: qbittorrent (')"
rm /install/.qbittorrent.lock
SKIPCRACKLIB=true BOX_PASSWORD=New-pw2 bash "$box" chpasswd master1 >/dev/null 2>&1
check "changed everywhere" "0 New-pw2" "$? $(_get_user_password master1)"

# shellcheck disable=SC1090 # the function as box has it
. <(sed -n '/^function _upgraded_by_apt/,/^}/p' "$box")
check "neither Jellyfin nor swizdash: nothing to say" "" "$(_upgraded_by_apt)"
touch /install/.swizdash.lock
check "Node.js comes with swizdash" "Node.js." "$(_upgraded_by_apt | tr -s '[:space:]' ' ' | grep -oP 'system: \K.*(?= Run)')"
touch /install/.jellyfin.lock
check "both" "Jellyfin and Node.js." "$(_upgraded_by_apt | tr -s '[:space:]' ' ' | grep -oP 'system: \K.*(?= Run)')"
rm /install/.{swizdash,jellyfin}.lock

exit "$fails"

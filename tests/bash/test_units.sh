#!/bin/bash
# sources/functions/units: box update brings an app's unit up to date, and puts the former one back when it does not stay up
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/units
. /etc/swizzin/sources/functions/units

file=/etc/systemd/system/rtorrent@.service
up=1
systemctl() { [[ $* != *is-active* || -n $up ]]; }
# a unit that says "bad" does not stay up
restart_checked() {
    (($# > 1)) || return 0
    echo "$2" >>/root/restarts
    ! grep -q bad "$file"
}
# update <content>: its exit code, the unit, and what restarted
update() {
    : >/root/restarts
    unit_update rtorrent "$1" >/dev/null
    echo "$? $(cat "$file") $(paste -sd ' ' /root/restarts)"
}
check "a new unit restarts the app" "0 one rtorrent@master1" "$(update one)"
check "the same one does nothing" "0 one " "$(update one)"
check "one that does not stay up: the former one is back" "1 one rtorrent@master1 rtorrent@master1" "$(update bad)"
up=
check "an app that is stopped stays stopped" "0 two " "$(update two)"
check "no draft left behind" "" "$(compgen -G "$file.*")"

for app in rtorrent qbittorrent filebrowserquantum; do
    # shellcheck source=/dev/null
    text=$(. "/etc/swizzin/sources/functions/$app" && "${app}_unit")
    check "$app: its sandbox, its keys hidden, what a login reads closed, no way through /proc, its stop" "1 1 1 1 1" \
        "$(grep -c '^ProtectSystem=full$' <<<"$text") $(grep -c '^InaccessiblePaths=.*ssh' <<<"$text") $(grep -c '^ReadOnlyPaths=.*/\.bash_profile .*/\.pam_environment .*/\.config/systemd ' <<<"$text") $(grep -c '^PrivateUsers=yes$' <<<"$text") $(grep -c '^TimeoutStopSec=' <<<"$text")"
done
rm -f "$file"

exit "$fails"

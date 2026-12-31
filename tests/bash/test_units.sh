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

# not_in_unit <text> <line>...: prints the lines the unit does not have
not_in_unit() {
    local text=$1 line
    shift
    for line in "$@"; do grep -qxF -- "$line" <<<"$text" || echo "$line"; done
}
limits=(SystemCallFilter=@system-service SystemCallErrorNumber=EPERM SystemCallArchitectures=native RestrictNamespaces=yes
    RestrictRealtime=yes ProtectKernelLogs=yes ProtectHostname=yes ProtectClock=yes "RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK")
# swizdash's function writes its units, the others print theirs
swizdash_unit() { swizdash_units && cat /etc/systemd/system/swizdash.service; }
for app in rtorrent qbittorrent swizdash; do
    # shellcheck source=/dev/null
    text=$(. "/etc/swizzin/sources/functions/$app" && "${app}_unit")
    check "$app: its limits on system calls and networks" "" "$(not_in_unit "$text" "${limits[@]}")"
    # an empty list, or a second value, would lift them
    check "$app: none of them lifted" "0 1 1" \
        "$(grep -cx 'SystemCallFilter=' <<<"$text") $(grep -c '^RestrictNamespaces=' <<<"$text") $(grep -c '^RestrictAddressFamilies=' <<<"$text")"
    # systemd adds up the SystemCallFilter lines, and takes the last NoNewPrivileges
    case $app in
    rtorrent) check "$app: and the call its log makes" 1 "$(grep -cx 'SystemCallFilter=mincore' <<<"$text")" ;;
    swizdash) check "$app: it can use sudo" "NoNewPrivileges=no" "$(grep '^NoNewPrivileges=' <<<"$text" | tail -n 1)" ;;
    *) ;;
    esac
done
rm -f "$file" /etc/systemd/system/swizdash.{socket,service}

exit "$fails"

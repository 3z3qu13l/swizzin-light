#!/bin/bash
# sources/functions/firststart: an app that starts without a login is closed until it has one, whatever stops its install
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

d=/etc/systemd/system/app.service.d
rules=/var/lib/swizzin/swizzin_firststart_app.nft
systemctl() {
    [[ $1 == *is-active* || $2 == is-active ]] && return 0
    echo "$*" >>/root/systemctl
}
nft() {
    echo "$*" >>/root/nft
    [[ $1 != -f || -z $refused ]]
}
# state: the drop-ins and the rules there are
state() { find "$d" "$rules" -type f -printf '%f\n' 2>/dev/null | LC_ALL=C sort | paste -sd ' '; }

# in a subshell, as an install: its EXIT trap runs
(
    firststart_offline app 8096 8920
    state >/root/during
    grep -oE 'dport \{ [^}]*\} meta skuid \{ [^}]*\} accept' "$rules" >/root/allowed
    exit 1
) >/dev/null 2>&1
check "during the install, closed to the network and to the other accounts" "swizzin-firststart-guard.conf swizzin-firststart.conf swizzin_firststart_app.nft" "$(cat /root/during)"
check "to the network by systemd" "IPAddressDeny=any IPAddressAllow=localhost" "$(grep ^IP "$d/swizzin-firststart.conf" | paste -sd ' ')"
check "only root, nginx and the master reach its ports" "dport { 8096,8920 } meta skuid { 0, $(id -u www-data), $(id -u master1) } accept" "$(cat /root/allowed)"
check "an install that stops there: the app is stopped, and still closed at its next start" "stop app 2" "$(grep stop /root/systemctl) $(find "$d" -name '*.conf' | wc -l)"
check "its rules are off meanwhile: its port may be another's" "delete table inet swizzin_firststart_app" "$(tail -n 1 /root/nft)"

rm -f /root/systemctl
(
    firststart_offline app 8096
    firststart_online app
    state >/root/during
) >/dev/null 2>&1
check "once it has its login, open" "" "$(cat /root/during)"
check "and started again, not stopped" "try-restart app" "$(grep -v daemon-reload /root/systemctl)"
check "no folder left" "" "$(ls -d "$d" 2>/dev/null)"

rm -f /root/systemctl
check_rc "a login that could not be set ends the install" 1 eval '(firststart_offline app 8096; install_no_login app App)'
check "with the app off, at boot too" "disable -q --now app" "$(grep -v daemon-reload /root/systemctl)"
check "and closed if it is started by hand" swizzin-firststart.conf "$(find "$d" -name swizzin-firststart.conf -printf '%f')"
firststart_drop app
check "its removal opens all" "" "$(state)"

refused=1
check "rules that cannot be loaded: said, and the network stays closed" "1 swizzin-firststart.conf" "$( (
    firststart_offline app 8096 && trap - EXIT
    trap - EXIT
    state >/root/during
) 2>&1 | grep -c 'Could not load the firewall rules') $(cat /root/during)"
firststart_drop app

exit "$fails"

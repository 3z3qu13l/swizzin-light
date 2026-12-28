#!/bin/bash
# sources/functions/apt: the packages an install added, several packages in one call, a lock that stays held
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

installed=" had "
check_installed() { [[ $installed == *" $1 "* ]]; }

apt_record_added app/packages had new1 new2
check "only what the server lacks is recorded" "new1 new2" "$(swizdb get app/packages)"
# the first try stopped after new1
installed=" had new1 "
apt_record_added app/packages had new1 new2
check "a second try still knows what the first one installed" "new1 new2" "$(swizdb get app/packages)"
# apt-get fails on the package "bad", alone or among others
calls=
apt-get() {
    calls+="${*: -$count} | "
    [[ " $* " != *" bad "* ]]
}
_apt_packages=(a bad c)
count=3
_apt_ignore_errors=
_apt_get_packages install
check "all the packages in one call" "1 a bad c | " "$? $calls"
calls=
count=1
_apt_ignore_errors=true
_apt_get_packages install
check "one that fails does not hold back the others, errors ignored" "1 c | a | bad | c | " "$? $calls"

_apt_wait_locks() { return 1; }
unset _apt_ignore_errors
check_rc "a lock still held stops the script" 1 eval '(_check_dpkg_lock; exit 0)'
_apt_ignore_errors=true
check_rc "unless errors are ignored" 0 eval '(_check_dpkg_lock; exit 0)'

# in a subshell, whose calls only a file remembers
systemctl() { echo "$1" >>/root/systemctl; }
apt_install() { [[ $1 != broken ]] || exit 7; }
apt_install_masked app -- fine
check "the unit of a package is unmasked after its install" "mask unmask" "$(paste -sd ' ' /root/systemctl)"
rm /root/systemctl
check_rc "a failed apt ends the script" 7 eval '(apt_install_masked app -- broken)'
check "and leaves nothing masked" "mask unmask" "$(paste -sd ' ' /root/systemctl)"

exit "$fails"

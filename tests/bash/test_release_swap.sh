#!/bin/bash
# release_swap (sources/functions/releases): the new release in place, or the old one back with its data
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

# a unit "app" whose state is a file, as release_swap runs in subshells here: active, or $crashed when it is no longer, for $result
crashed=inactive result=exit-code
systemctl() {
    case "$*" in
    *is-active*) if [[ -f /root/active ]]; then echo active; else echo "$crashed" && return 3; fi ;;
    show*) echo "$result" ;;
    start*) touch /root/active ;;
    stop*) rm -f /root/active ;;
    *) ;;
    esac
}
data=/home/master1/.config/app
# answers when the release in place is not marked broken; a start migrates the data
answers() {
    _as_user master1 sh -c "cat /opt/app/version > $data/app.db"
    [[ ! -f /opt/app/broken ]]
}
# setup <new release's version> [broken]
setup() {
    rm -rf /opt/app /opt/app.*
    mkdir -p /opt/app /opt/app.new
    echo old >/opt/app/version
    echo "$1" >/opt/app.new/version
    [[ -z $2 ]] || touch /opt/app.new/broken
    _as_user master1 mkdir -p "$data"
    _as_user master1 rm -f "$data"/*
    echo old | _as_user master1 tee "$data/app.db" >/dev/null
    touch /root/active
}
state() {
    # shellcheck disable=SC2012 # plain names
    echo "$(cat /opt/app/version) data:$(cat "$data/app.db") $([[ -f /root/active ]] && echo running || echo stopped) left:$(ls -d /opt/app.* 2>/dev/null | paste -sd ' ')"
}
swap() { release_swap App app /opt/app 2 1 "${1:-answers}" master1 "$data" app.db; }

setup new
check_rc "a release that answers" 0 eval '(swap)'
check "is in place" "new data:new running left:" "$(state)"
check "with a copy of the data before it" "old" "$(cat "$data/app.db.swizzin-1.bak")"

setup new broken
check_rc "a release that does not answer" 1 eval '(swap)'
check "leaves the old one and its data" "old data:old running left:" "$(state)"

setup new
_as_user master1 touch "$data"/{app.db.mine.bak,app.db.swizzin-0.bak}
check_rc "another release" 0 eval '(swap)'
check "replaces swizzin's own copy only" "app.db.mine.bak app.db.swizzin-1.bak" "$(cd "$data" && echo ./*.bak | sed 's|\./||g')"

# app.db had a copy, which is gone since; app.db-wal was not there
setup new
_as_user master1 touch "$data/app.db-wal"
check "a file whose copy is gone" " app.db" "$(release_restore master1 "$data" swizzin-1.bak "app.db " app.db app.db-wal)"
check "stays, not one the new release made" "app.db" "$(ls "$data")"

# units NEW or OLD: what release_units was asked before each start
units() { echo "$1" >>/root/units; }
setup new broken
check_rc "a release with units of its own that does not answer" 1 eval '(release_units=units swap)'
check "the former ones are back with it" "new old" "$(paste -sd ' ' /root/units)"

setup new
rm /root/active
check_rc "an app that was stopped" 0 eval '(swap)'
check "stays stopped" "new data:old stopped left:" "$(state)"

for crashed in activating failed; do
    setup new
    rm /root/active
    check_rc "an app that is $crashed" 0 eval '(swap)'
    check "is started and checked" "new data:new running left:" "$(state)"
    setup new broken
    rm /root/active
    check_rc "$crashed, and the new release does not answer" 1 eval '(swap)'
    check "the old one is back" "old data:old running left:" "$(state)"
done
setup new
rm /root/active
result=timeout
check_rc "one the admin stopped, killed as it took too long" 0 eval '(swap)'
check "stays stopped too" "new data:old stopped left:" "$(state)"
crashed=inactive result=exit-code

setup new broken
_as_user master1 touch "$data/app.db.swizzin-0.bak"
check_rc "a release that does not answer, over data maybe damaged" 1 eval '(swap)'
check "leaves the older copy" "app.db.swizzin-0.bak app.db.swizzin-1.bak" "$(cd "$data" && echo ./*.bak | sed 's|\./||g')"

setup new
# a data folder its owner cannot write in
chmod 555 "$data"
check_rc "data that cannot be copied" 1 eval '(swap)'
check "changes nothing" "old running" "$(cat /opt/app/version) $([[ -f /root/active ]] && echo running)"

exit "$fails"

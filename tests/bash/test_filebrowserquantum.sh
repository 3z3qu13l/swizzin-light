#!/bin/bash
# sources/functions/filebrowserquantum: it never keeps the master's password, which opens SSH and sudo
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/filebrowserquantum
. /etc/swizzin/sources/functions/filebrowserquantum

conf=/home/master1/.config/filebrowserquantum
_as_user master1 mkdir -p "$conf"
printf 'http:\n  port: 10700\n  baseURL: /filebrowserquantum/\n' | _as_user master1 tee "$conf/config.yaml" >/dev/null
# the app: its password is in $app/set, its CLI reads the new one on stdin, as the master
app=/opt/fbq
mkdir -p "$app"
printf '#!/bin/sh\n[ ! -e %s/broken ] || exit 1\ncat >%s/set\n' "$app" "$app" >"$app/filebrowser"
chmod 755 "$app/filebrowser"
touch "$app/set"
chown master1 "$app/set"
fbq_bin=$app/filebrowser
up=1
systemctl() {
    [[ $* == *is-active* ]] || return 0
    [[ $* == *-q* ]] || if [[ -n $up ]]; then echo active; else echo inactive; fi
    [[ -n $up ]]
}
curl() {
    local given
    given=$(sed -n 's/^header = "X-Password: \(.*\)"$/\1/p')
    if [[ -n $busy ]]; then
        printf 429
    elif [[ $given != "$(jq -Rrs @uri "$app/set")" ]]; then
        echo refused >>"$app/refused"
        printf 401
    else
        printf '%s' "${factor:+403}" | grep . || printf 200
    fi
}
_fbq_answers() { [[ -z $dead ]]; }
# is <password>: the app now has it
is() { printf '%s' "$1" >"$app/set"; }
own() { cut -d: -f2- "$fbq_info" 2>/dev/null; }

_write_info master1 'Mas"ter: pw%'
is 'Mas"ter: pw%'
check_rc "a password with signs is sent whole" 0 fbq_opens_with_master
is other
check_rc "another one is refused" 1 fbq_opens_with_master
check_rc "an app that has another password" 0 fbq_leave_master
check "keeps it" "other " "$(cat "$app/set") $(own)"

is 'Mas"ter: pw%'
check "one that opens with the master's gets its own, and it is said" 1 "$(fbq_leave_master | grep -c WARN)"
check "a random one, in a file of root's" "16 600 root" "$(own | tr -d '\n' | wc -c) $(stat -c '%a %U' "$fbq_info")"
check "which is the app's" "$(own)" "$(cat "$app/set")"
check_rc "the master's no longer opens it" 1 fbq_opens_with_master
rm "$app/refused"
check "nothing more the next time, not even a refused login" " " "$(fbq_leave_master) $(cat "$app/refused" 2>/dev/null)"

before=$(own)
is 'Mas"ter: pw%'
fbq_leave_master >/dev/null
check "stopped before it was set: the same one is set again" "$before" "$(cat "$app/set")"

is 'Mas"ter: pw%'
touch "$app/broken"
check_rc "one that cannot be set: box update fails" 1 fbq_leave_master
rm "$app/broken"
factor=1
check "with a second factor, which that would turn off: said, and left" "1 Mas\"ter: pw%" "$(fbq_leave_master | grep -c WARN) $(cat "$app/set")"
factor=
busy=1
check_rc "no clear answer: box update fails" 1 fbq_leave_master
check "and says so" 1 "$(fbq_leave_master | grep -c 'no clear answer')"
check_rc "which is not a refusal" 2 fbq_opens_with_master
busy=
dead=1
check_rc "an app that does not start again: box update fails" 1 fbq_leave_master
dead=
: >/root/.master.info
check_rc "no master's password to try" 2 fbq_opens_with_master
_write_info master1 'Mas"ter: pw%'
up=
check "one that is stopped is left" "" "$(fbq_leave_master)"
rm "$fbq_info"
check "but said when it was never checked" 1 "$(fbq_leave_master | grep -c 'is stopped')"

rm -rf "$app" "$conf" "$fbq_info"

exit "$fails"

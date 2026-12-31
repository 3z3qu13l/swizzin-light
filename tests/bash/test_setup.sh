#!/bin/bash
# setup.sh: the password it makes stays out of what it prints, a run after a failure keeps the user of the first one, and the
# apps chosen go to box install in an order that works
# shellcheck disable=SC2030,SC2031,SC2034,SC2329 # read or called by the function tested, each time in a subshell

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# these functions alone: the rest of the file installs
for name in _existing_master _option_parse _choices _install; do
    # shellcheck source=/dev/null
    . <(sed -n "/^function $name() {/,/^}/p" /etc/swizzin/setup.sh)
done

info=/root/.master.info
# again <user> <password>: the exit code, then the user and the password the run goes on with
again() (
    user=$1 pass=$2
    # out of the function's own redirection, in which it exits
    exec 3>&1
    trap 'echo "$? ${user} ${pass-none}" >&3' EXIT
    _existing_master >/root/out 2>&1
)
check "without a user given" "0 master1 none" "$(again "" "")"
check "with the same one" "0 master1 none" "$(again master1 Master-pw)"
check "another password is not used, and said" "0 master1 none 1" "$(again master1 other) $(grep -c 'is not used' /root/out)"
check "which stays" Master-pw "$(_get_user_password master1)"
check "another user is refused" "1 user1 Master-pw" "$(again user1 Master-pw)"
echo "gone:pw" >"$info"
check "a user of a backup, without account here" "1  " "$(again "" "")"
: >"$info"
check "a file that names nobody" "1  " "$(again "" "")"
rm "$info"
check "a first run" "0 user1 pw" "$(again user1 pw)"

# made <option>...: whether a password is made from them, and whether it is in what setup prints or logs
made() (
    unset pass
    export log=/root/setup.log
    : >"$log"
    _option_parse "$@" >/root/out 2>&1
    grep -qF -- "${pass:-none given}" /root/out "$log" && echo shown
    echo "${#pass}"
)
check "an empty password: one is made, and not shown" 16 "$(made --unattend --user user1 --pass "")"
check "the file it is in is" 1 "$(tr -s '[:space:]' ' ' </root/out | grep -c '/root/.master.info')"
check "none given: none is made" 0 "$(made --unattend --user user1)"
printf '%s\n' 'pass=' 'packages="rtorrent: rutorrent"' >/root/answers.env
check "an empty one in the file of answers: one is made" 16 "$(made --env /root/answers.env)"
check "but not in place of BOX_PASSWORD" Given-pw "$(BOX_PASSWORD=Given-pw && _option_parse --env /root/answers.env >/dev/null 2>&1 && echo "$pass")"
check "its apps" "2 rtorrent rutorrent" "$(_option_parse --env /root/answers.env >/dev/null 2>&1 && echo "${#installArray[@]} ${installArray[*]}")"

# refused <VARIABLE=value>: whether setup stops before it changes anything
refused() (
    export "${1?}"
    (_option_parse --unattend >/dev/null 2>&1) && echo no || echo yes
)
check "an answer about the updates that is none, or an address of the alerts that cannot work" "yes no yes no" \
    "$(refused AUTO_UPDATES=maybe) $(refused AUTO_UPDATES=no) $(refused ALERTS_URL=http://a/b) $(refused ALERTS_URL=https://a/b)"
printf '%s\n' 'ALERTS_URL=https://ntfy.example/secret-topic' >/root/answers.env
check "that address is not shown, and leaves the environment" "0 none" \
    "$(_option_parse --env /root/answers.env >/root/out 2>&1 && echo "$(grep -c secret-topic /root/out) ${ALERTS_URL-none}")"

# queued <app>...: what box is asked to install for these
queued() (
    installArray=("$@")
    bash() { echo "${@:2}" >/root/queue; }
    : >/root/queue
    _install >/dev/null
    cat /root/queue
)
check "nginx, then rTorrent before its interface" "install nginx rtorrent rutorrent swizdash" "$(queued rutorrent "" rtorrent swizdash)"
check "nginx alone" "install nginx" "$(queued)"
touch /install/.nginx.lock
check "not again once it is there" "install jellyfin" "$(queued jellyfin)"
check "and nothing at all" "" "$(queued)"
# chosen <what whiptail answers> [<its exit code>]: the apps kept from the menu
chosen() (
    answer=$1 code=${2:-0} installArray=()
    whiptail() { echo "$*" >/root/asked && printf '%s' "$answer" >&2 && return "$code"; }
    _choices
    echo "${#installArray[@]} ${installArray[*]}"
)
check "the apps ticked" "2 rtorrent jellyfin" "$(chosen $'rtorrent\njellyfin')"
check "none ticked" "0 " "$(chosen "")"
check "a menu that is cancelled ends setup" "" "$(chosen "" 1)"
touch /install/.rtorrent.lock
chosen "" >/dev/null
check "an app that is there is not offered" "no yes" "$(for app in rtorrent rutorrent; do grep -q " $app " /root/asked && echo yes || echo no; done | paste -sd ' ')"
rm -f /install/.{nginx,rtorrent}.lock

exit "$fails"

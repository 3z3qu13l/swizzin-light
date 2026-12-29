#!/bin/bash
# setup.sh: the password it makes stays out of what it prints, and a run after a failure keeps the user of the first one
# shellcheck disable=SC2030,SC2031,SC2034 # read by the function tested, each time in a subshell

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# these functions alone: the rest of the file installs
for name in _existing_master _option_parse; do
    # shellcheck source=/dev/null
    . <(sed -n "/^function $name() {/,/^}/p" /etc/swizzin/setup.sh)
done

info=/root/.master.info
# again <user> <password>: the exit code, then the user and the password the run goes on with
again() (
    user=$1 pass=$2
    touch /root/results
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
check "with nothing left to install" "" "$(ls /root/results 2>/dev/null)"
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

exit "$fails"

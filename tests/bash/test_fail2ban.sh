#!/bin/bash
# sources/functions/fail2ban: the jails that do not run are named, from one fail2ban-client, asked again only after a reload
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/fail2ban
. /etc/swizzin/sources/functions/fail2ban

f2b_log=/root/fail2ban.log
jails=" sshd sshd-net6 web web-net6 "
level=INFO
# fail2ban-client -i: its prompt, not followed by what it reads, then the answer
fail2ban-client() {
    local question
    echo "$*" >>/root/f2b-calls
    [[ $1 == -i ]] || return 0
    printf 'Fail2Ban reads log file\n\n'
    while printf 'fail2ban> ' && read -r question && [[ $question != exit ]]; do
        case $question in
        "get logtarget") printf 'Current logging target is:\n%s\n' "\`- $f2b_log" ;;
        "get loglevel") echo "Current logging level is '$level'" ;;
        *)
            read -r _ question _ <<<"$question"
            if [[ $jails == *" $question "* ]]; then
                printf '%s\n' "The following regular expression are defined:" "|- [0]: a" "\`- [1]: b"
            else
                echo "Sorry but the jail '$question' does not exist"
            fi
            ;;
        esac
    done
}
nft() { :; }
systemctl() { [[ $* == *is-active* ]]; }
# runs <jail>...: the exit code of f2b_jails_run, then what its warnings name
runs() {
    f2b_jails_run "$@" >/root/out 2>&1
    echo "$? $(grep -oE 'jail [a-z0-9-]+|INFO level' /root/out | paste -sd ' ')"
}

check "all of them run" "0 " "$(runs sshd web)"
jails=" sshd sshd-net6 web "
check "one without its IPv6 jail" "1 jail web-net6" "$(runs sshd web)"
jails=" sshd sshd-net6 "
check "one that does not run" "1 jail web" "$(runs sshd web)"
jails=" web web-net6 "
check "sshd is fail2ban's own" "0 " "$(runs sshd web)"
level=ERROR
check "the log the IPv6 jails read" "1 INFO level" "$(runs web)"
level=INFO

mkdir -p /etc/fail2ban/{jail,filter,action}.d
# off <line of a .local file>...: whether the jail web is turned off by them
off() { printf '%s\n' "$@" >/etc/fail2ban/jail.d/admin.local && if _f2b_turned_off web; then echo yes; else echo no; fi; }
check "a jail the admin turned off" yes "$(off '[web]' 'enabled = false')"
check "another one off says nothing of it" no "$(off '[web]' 'maxretry = 3' '[other]' 'enabled = false')"
check "written in other ways" "yes yes yes" "$(off '[web]' 'enabled = false ; why') $(off '[web]' '  enabled = Off') $(off '[web] ; mine' 'enabled=0')"
printf '[web]\nenabled = false' >/etc/fail2ban/jail.local
check "a file without a last newline, before another" yes "$(off '[other]' 'enabled = true')"
rm /etc/fail2ban/jail.local
check "the last word counts" no "$(off '[web]' 'enabled = no' '[web]' 'enabled = true')"
rm -f /etc/fail2ban/jail.d/admin.local

# written: what fail2ban-client was asked when the jail file is written
written() {
    : >/root/f2b-calls
    f2b_jails_write /etc/fail2ban/jail.d/test.conf "[web]" web >/dev/null 2>&1
    paste -sd ' ' /root/f2b-calls
}
check "a new file: read, then checked" "reload -i" "$(written)"
check "nothing new: asked once" "-i" "$(written)"
jails=" "
check "a jail that does not run: read again, then checked" "-i reload -i" "$(written)"
rm -f /etc/fail2ban/jail.d/test.conf

exit "$fails"

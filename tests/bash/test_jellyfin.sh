#!/bin/bash
# sources/functions/jellyfin: the first-run wizard, finished by swizzin, by an install that was cut, or by someone else
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/jellyfin
. /etc/swizzin/sources/functions/jellyfin

systemctl() { :; }
unit_has_port() { :; }
# a Jellyfin whose wizard is finished or not, and whose admin has the password in /root/set
curl() {
    local body
    case "$*" in
    *System/Info/Public*) echo "{\"StartupWizardCompleted\": $wizard}" ;;
    *AuthenticateByName*)
        body=$(cat)
        [[ $(jq -r .Pw <<<"$body") == "$(cat /root/set)" ]] || return 22
        echo '{"AccessToken": "t", "User": {"Policy": {"IsAdministrator": true}}}'
        ;;
    *Startup/User*--data* | *--data*Startup/User*) jq -r .Password >/root/set ;;
    *) ;;
    esac
}

# shellcheck disable=SC2034 # read by the functions: not the file of the server this runs on
jellyfin_xml=/root/network.xml
check "its address, on its default port" https://127.0.0.1:8920 "$(_jellyfin_api)"
echo '<NetworkConfiguration><InternalHttpsPort>18920</InternalHttpsPort><BaseUrl>/media</BaseUrl></NetworkConfiguration>' >/root/network.xml
check "on the one of its settings" https://127.0.0.1:18920/media "$(_jellyfin_api)"
jellyfin_xml=/root/none.xml

swizdb set jellyfin/new yes
wizard=false
check_rc "a first install" 0 jellyfin_finish_wizard
check "its admin's password is the one of its file" "$(cat /root/set)" "$(cut -d: -f2- /root/.jellyfin.info)"
check "which is root's only" "$(stat -c '%U %a' /root/.jellyfin.info)" "root 600"
check "and not the master's" "$([[ $(cat /root/set) =~ ^[A-Za-z0-9]{16}$ && $(cat /root/set) != "$(_get_user_password "$(_get_master_username)")" ]] && echo yes)" yes

# as box runs an install: a process of its own, which only gets the functions exported
check "an install reads it" "$(bash -c '. /etc/swizzin/sources/functions/jellyfin && rm /root/.jellyfin.info && _own_password "$jellyfin_info" master1' | wc -c)" 17
echo "master1:$(cat /root/set)" >/root/.jellyfin.info

swizdb set jellyfin/new yes
wizard=true
check_rc "an install cut right after it made the admin: the next one goes on" 0 jellyfin_finish_wizard
check_rc "it is no longer a first install" 1 swizdb get jellyfin/new

swizdb set jellyfin/new yes
echo theirs >/root/set
check_rc "someone else's admin" 1 jellyfin_finish_wizard
check_rc "is still one at the next install" 0 swizdb get jellyfin/new
swizdb clear jellyfin/new
check_rc "the settings kept from an earlier install" 0 jellyfin_finish_wizard

exit "$fails"

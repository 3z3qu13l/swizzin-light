#!/bin/bash
# sources/functions/jellyfin: the first-run wizard, finished by swizzin, by an install that was cut, or by someone else
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/jellyfin
. /etc/swizzin/sources/functions/jellyfin

systemctl() { :; }
unit_has_port() { :; }
# a Jellyfin whose wizard is finished or not, and whose admin has $admin_password
curl() {
    local body
    case "$*" in
    *System/Info/Public*) echo "{\"StartupWizardCompleted\": $wizard}" ;;
    *AuthenticateByName*)
        body=$(cat)
        [[ $(jq -r .Pw <<<"$body") == "$admin_password" ]] || return 22
        echo '{"AccessToken": "t", "User": {"Policy": {"IsAdministrator": true}}}'
        ;;
    *Startup/User*--data* | *--data*Startup/User*) admin_password=$(jq -r .Password) && echo "$admin_password" >/root/set ;;
    *) ;;
    esac
}

swizdb set jellyfin/new yes
wizard=true admin_password=Master-pw
check_rc "an install cut right after it made the admin: the next one goes on" 0 jellyfin_finish_wizard
check_rc "it is no longer a first install" 1 swizdb get jellyfin/new

swizdb set jellyfin/new yes
admin_password=theirs
check_rc "someone else's admin" 1 jellyfin_finish_wizard
check_rc "is still one at the next install" 0 swizdb get jellyfin/new
swizdb clear jellyfin/new
check_rc "the settings kept from an earlier install" 0 jellyfin_finish_wizard

exit "$fails"

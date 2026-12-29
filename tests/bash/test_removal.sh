#!/bin/bash
# sources/functions/utils: remove_app and remove_unit delete what they should and keep the rest
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

systemd=/etc/systemd/system
systemctl() { echo "$*" >>/root/systemctl; }
# there <path>...: those that exist, by their name
there() {
    local p
    for p in "$@"; do [[ ! -e $p ]] || printf '%s ' "${p##*/}"; done
}

# setup: an app with its code, the folder of an interrupted upgrade, its data in the home, its unit and its conf
setup() {
    rm -rf /opt/app* "$systemd"/app* /home/user1/.config/app /etc/nginx/apps/app.conf /root/systemctl
    mkdir -p /opt/app/config /opt/app/bin /opt/app.old "$systemd/app.service.d"
    touch /opt/app/program /etc/nginx/apps/app.conf "$systemd/app.service" "$systemd"/app.service.d/override.conf
    _as_user user1 mkdir -p /home/user1/.config/app
    _as_user user1 touch /home/user1/.config/app/db
    touch /install/.app.lock
}
data=/home/user1/.config/app

setup
APP_PURGE=no remove_app app App "database and settings" "$data" user1 /opt/app >/root/out
check "the data kept" "db" "$(ls "$data")"
check "the rest gone" "" "$(there /opt/app /opt/app.old "$systemd/app.service" /etc/nginx/apps/app.conf /install/.app.lock)"
check "but for the admin's drop-in" "override.conf" "$(ls "$systemd/app.service.d")"
check "it says so" yes "$(grep -q "App's database and settings stay in" /root/out && echo yes)"
check "the unit stopped" yes "$(grep -q '^disable --now -q app$' /root/systemctl && echo yes)"

setup
APP_PURGE=yes remove_app app App "database and settings" "$data" user1 /opt/app >/dev/null
check "the data deleted when asked" "" "$(there "$data" /opt/app /install/.app.lock)"

setup
APP_PURGE=no remove_app app App settings /opt/app - >/dev/null
check "an app that is its own data stays whole" "bin config program" "$(find /opt/app -mindepth 1 -printf '%f\n' | sort | paste -sd ' ')"

# a site of the admin's own named after an app that has no port of its own
setup
touch /etc/nginx/sites-enabled/app
APP_PURGE=no remove_app app App settings "$data" user1 /opt/app >/dev/null
check "the admin's site stays" "app " "$(there /etc/nginx/sites-enabled/app)"
swizdb set app/nginx-port 10001
APP_PURGE=no remove_app app App settings "$data" user1 /opt/app >/dev/null
check "the app's own goes, its port kept with its data" "nginx-port " "$(there /etc/nginx/sites-enabled/app "$dbdir/app/nginx-port")"
touch /etc/nginx/sites-enabled/app
APP_PURGE=yes remove_app app App settings "$data" user1 /opt/app >/dev/null
check "its port forgotten with its data" "" "$(there /etc/nginx/sites-enabled/app "$dbdir/app/nginx-port")"

# an instance goes with its template
rm -rf "$systemd"/app*
touch "$systemd/app@.service"
remove_unit app@user1
check "the template gone" "" "$(there "$systemd/app@.service")"

# apt that takes the packages away, or refuses
refused=''
apt_remove_installed() { echo "apt $*" >>/root/systemctl && [[ -z $refused ]]; }
_check_dpkg_lock() { :; }
# removal: the exit code of a script that removes an app that runs, then what it asked, in order
removal() {
    : >/root/systemctl
    (
        apt_remove_stopped app pack1 pack2
        echo after >>/root/systemctl
    )
    echo "$? $(paste -sd , /root/systemctl)"
}
check "the app stopped, then its packages" "0 -q is-active app,stop app,apt pack1 pack2,after" "$(removal)"
refused=1
check "apt refuses: it runs again, and the script ends there" "1 -q is-active app,stop app,apt pack1 pack2,start app" "$(removal)"

remove_units=(app-setup.timer app)
touch "$systemd"/app{,-setup}.service "$systemd/app-setup.timer"
APP_PURGE=no remove_app app App settings "$data" user1 >/dev/null
check "the units the script names" "app-setup.service " "$(there "$systemd"/app{,-setup}.service "$systemd/app-setup.timer")"

exit "$fails"

#!/bin/bash
# The updates installed every day (sources/functions/autoupdates), read by the real apt-config, and the alerts
# (sources/functions/alerts): what is sent, when, and where the address shows
# shellcheck disable=SC2034,SC2329 # read or called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/autoupdates
. /etc/swizzin/sources/functions/autoupdates
# shellcheck source=sources/functions/alerts
. /etc/swizzin/sources/functions/alerts

# the programs box starts are not functions of this test
bin=/root/bin
mkdir -p "$bin" /install
# an app another test left would be a problem
rm -f /install/.*.lock
PATH=$bin:$PATH
# units: those that failed, as systemctl lists them. It says yes to all the rest
cat >"$bin/systemctl" <<'EOF'
#!/bin/bash
echo "$*" >>/root/units.log
[[ $* != *--failed* ]] || cat /root/units
EOF
# the disk of this machine may be full. / and /home on the same one
cat >"$bin/df" <<'EOF'
#!/bin/bash
printf 'Filesystem Mounted Use%%\n/dev/a / %s%%\n/dev/a /home %s%%\n' "$(cat /root/used)" "$(cat /root/used)"
EOF
# a server on a branch of its own
cat >"$bin/git" <<'EOF'
#!/bin/bash
[[ $* == *"rev-parse origin/master" ]] && echo b || echo a
EOF
chmod 755 "$bin"/*
: >/root/units
echo 50 >/root/used

# the updates, with the settings the package comes with
apt_install() { package=$1; }
check_installed() { [[ $1 == "$package" ]]; }
package=
check_rc "no update by itself without the package" 1 auto_updates_active
printf 'APT::Periodic::Unattended-Upgrade "1";\n' >/etc/apt/apt.conf.d/20auto-upgrades
printf 'Unattended-Upgrade::Origins-Pattern { "origin=Debian,label=Debian-Security"; };\n' >/etc/apt/apt.conf.d/50unattended-upgrades
auto_updates_on >/dev/null
check "on: the package is installed, and runs" "unattended-upgrades 0" "$package $(auto_updates_active && echo 0)"
check "apt reads Debian's updates, and those of the two repositories" \
    "origin=Debian,label=Debian-Security|origin=Jellyfin,site=repo.jellyfin.org|origin=. nodistro,site=deb.nodesource.com" \
    "$(apt-config dump --format '%f=%v%n' | sed -n 's/^Unattended-Upgrade::Origins-Pattern::=//p' | paste -sd '|')"
auto_updates_off
check_rc "off: over the package's own setting" 1 auto_updates_active
echo 'APT::Periodic::Unattended-Upgrade "1";' >/etc/apt/apt.conf.d/99admin
check_rc "a later file of the admin's keeps them on: said" 1 auto_updates_off
rm /etc/apt/apt.conf.d/99admin
rm /etc/apt/apt.conf.d/{20auto-upgrades,50unattended-upgrades}

# setup.sh: the answer to the question, or none asked
# shellcheck source=/dev/null
. <(sed -n "/^function _choose_updates() {/,/^}/p" /etc/swizzin/setup.sh)
# chosen <unattend> <AUTO_UPDATES> <answer>
chosen() (
    unattend=$1 AUTO_UPDATES=$2 answer=$3
    ask() { echo asked >>/root/asked && return "$answer"; }
    : >/root/asked
    _choose_updates
    echo "${AUTO_UPDATES:-kept} $(wc -l </root/asked)"
)
check "setup run again keeps the choice" "kept 0" "$(chosen "" "" 0)"
rm "$auto_updates_conf"
check "setup asks" "yes 1 no 1" "$(chosen "" "" 0) $(chosen "" "" 1)"
check "but not unattended, nor when it is given" "yes 0 no 0" "$(chosen true "" 1) $(chosen "" no 0)"

# the alerts. curl: what it is asked, the config it reads and what it sends
curl() {
    echo "$*" >/root/args
    while (($#)); do
        [[ $1 != -K ]] || cat "$2" >/root/config
        shift
    done
    cat >/root/sent
    echo sent >>/root/count
    echo "$status"
}
status=200
alerts_box_lock=/root/alerts.lock
: >/root/count
topic=https://ntfy.example/secret-topic
for url in "http://ntfy.example/x" "https://a b" 'https://a"b' 'https://a\b' $'https://a\nurl = "https://b' ""; do
    check_rc "refused as an address: ${url@Q}" 1 alerts_url_ok "$url"
done
for status in 404 301 ""; do
    check_rc "an address that answers the first message with '$status'" 1 alerts_on "$topic"
done
check "leaves nothing" "" "$(ls "$alerts_info" "$alerts_unit".* 2>/dev/null)"
status=200
check_rc "one that takes it" 0 alerts_on "$topic"
check "is kept, root's only" "url=$topic 600" "$(cat "$alerts_info") $(stat -c %a "$alerts_info")"
check "goes to curl out of its command line" "url = \"$topic\" 0" "$(cat /root/config) $(grep -c secret-topic /root/args)"
check "nor in the log" 0 "$(grep -c secret-topic "$log")"
alerts_send https://discord.com/api/webhooks/1/x $'a "b"\nc'
check "Discord gets its form" $'a "b"\nc' "$(jq -r .content /root/sent)"
alerts_send https://hooks.slack.com/services/x "a"
check "Slack too" "a" "$(jq -r .text /root/sent)"

# round: what the hourly check sends, on one line, or nothing
round() {
    : >/root/count
    {
        alerts_check >/dev/null || echo failed
        [[ ! -s /root/count ]] || sed 1d /root/sent
    } | paste -sd ' '
}
check "no problem: no message" "" "$(round)"
echo "x.service loaded failed failed X" >/root/units
status=500
check "a message that is refused" "failed x.service failed" "$(round)"
status=200
touch "$alerts_box_lock"
exec 9<"$alerts_box_lock"
flock -n 9
check "not while box works" "" "$(round)"
exec 9<&-
check "is sent again" "x.service failed" "$(round)"
check "once" "" "$(round)"
echo 95 >/root/used
check "another problem: both" "/ is 95% full x.service failed" "$(round)"
echo 96 >/root/used
check "the same, a little worse" "" "$(round)"
echo 50 >/root/used
: >/root/units
check "none left" "" "$(round)"
check "is said" 1 "$(grep -c 'no problem any more$' /root/sent)"
check "once" "" "$(round && cat /root/count)"
bash /etc/swizzin/scripts/box status >/root/out 2>&1
check "box status keeps its screen" 1 "$(grep -c '^Updates' /root/out)"

alerts_off
check "off: nothing left" "" "$(ls "$alerts_info" "$alerts_unit".* "$dbdir/alerts/sent" 2>/dev/null)"
check "nor a unit enabled" 1 "$(grep -c 'disable --now -q swizzin-alerts.timer' /root/units.log)"
rm -r "$bin"

exit "$fails"

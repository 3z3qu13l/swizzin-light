#!/bin/bash
# sources/functions/localguard: which local port gets a rule, and for whom
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/localguard
. /etc/swizzin/sources/functions/localguard

id jellyfin >/dev/null 2>&1 || useradd --system jellyfin
master=$(id -u master1) jelly=$(id -u jellyfin) www=$(id -u www-data)
min=$(awk '$1 == "UID_MIN" {print $2}' /etc/login.defs) max=$(awk '$1 == "UID_MAX" {print $2}' /etc/login.defs)
people="0-$((min - 1)), $((max + 1))-65535, $master"
up=
systemctl() {
    case "$*" in
    *is-active*) [[ -n $up && $* == *"$up"* ]] ;;
    *is-enabled*) [[ -f /root/enabled ]] ;;
    enable*) echo "enable" >>/root/asked && touch /root/enabled ;;
    *) ;;
    esac
}
nft() { [[ $* != *"-c -f"* || ! -f /root/nft-refuses ]]; }
# connects <port>, answers <port>: the accounts that connect to it, those that answer on it
connects() { grep "dport $1 meta" "$local_guard_file" 2>/dev/null | grep -oP 'skuid { \K[^}]+(?= })'; }
answers() { grep "sport $1 meta" "$local_guard_file" 2>/dev/null | grep -oP 'skuid { \K[^}]+(?= })'; }
# conf <app> <port>: the app's nginx conf, with that port
conf() { printf 'location /%s/ {\n    proxy_pass http://127.0.0.1:%s;\n}\n' "$1" "$2" >"/etc/nginx/apps/$1.conf"; }

local_guard_update
check "no app, no rule" "" "$(ls "$local_guard_file" 2>/dev/null)"

conf qbittorrent 10500
local_guard_update qbittorrent
check "qBittorrent being installed: root, nginx and the master connect" "0, $www, $master" "$(connects 10500)"
check "only the master answers" "0, $master" "$(answers 10500)"
check "what is left is refused" 2 "$(grep -cE '10500 (reject|drop)' "$local_guard_file")"
check "the service enabled, once" enable "$(cat /root/asked)"
local_guard_update qbittorrent
check "not again when it is" enable "$(cat /root/asked)"
local_guard_update
check "its install given up: no rule" "" "$(ls "$local_guard_file" 2>/dev/null)"
up=qbittorrent@master1
local_guard_update
check "one that runs, its install failed" "0, $master" "$(answers 10500)"
up=

touch /install/.{qbittorrent,filebrowserquantum,jellyfin}.lock
conf filebrowserquantum 10600
# their own settings do not count: any app of the master writes them
_as_user master1 mkdir -p /home/master1/.config/qBittorrent
printf '[Preferences]\nWebUI\\Port=8096\n' | _as_user master1 tee /home/master1/.config/qBittorrent/qBittorrent.conf >/dev/null
local_guard_update
check "the ports of all of them" "10500 10600 8096 8920" "$(grep -oP 'dport \K[0-9]+(?= reject)' "$local_guard_file" | paste -sd ' ')"
check "Jellyfin: its own account answers" "0, $jelly" "$(answers 8920)"
check "the system's accounts and the master connect, no other person" "$people" "$(connects 8096)"
check "the same for FileBrowser Quantum" "$people" "$(connects 10600)"
mkdir -p /etc/jellyfin
echo '<NetworkConfiguration><InternalHttpPort>18096</InternalHttpPort></NetworkConfiguration>' >/etc/jellyfin/network.xml
chown -R jellyfin: /etc/jellyfin
local_guard_update
check "a port changed in Jellyfin's settings, the other its default" "0, $jelly 0, $jelly" "$(answers 18096) $(answers 8920)"

# Jellyfin's account writes its own ports
echo '<NetworkConfiguration><InternalHttpPort>10500</InternalHttpPort></NetworkConfiguration>' >/etc/jellyfin/network.xml
local_guard_update
check "a port Jellyfin takes from another app: the first rule wins" "0, $master" "$(answers 10500 | head -n 1)"
rm /etc/jellyfin/network.xml

sed -i 's/^UID_MAX.*/UID_MAX 65535/' /etc/login.defs
local_guard_update
check "no empty range when people have every number" "0-$((min - 1)), $master" "$(connects 8920)"
sed -i "s/^UID_MAX.*/UID_MAX $max/" /etc/login.defs

for port in 443 0 70000 "" 'x; flush ruleset'; do
    conf qbittorrent "$port"
    local_guard_update
    check "a qBittorrent port that could close the server, or is none: '$port'" 3 "$(grep -c 'dport [0-9]* reject' "$local_guard_file")"
done
conf qbittorrent 10700
before=$(cat "$local_guard_file")
touch /root/nft-refuses
check_rc "rules nft refuses" 1 local_guard_update
check "leave the former ones" "$before" "$(cat "$local_guard_file")"
rm -f /root/nft-refuses /install/.*.lock /etc/nginx/apps/{qbittorrent,filebrowserquantum}.conf
local_guard_update
check "the last app removed: nothing left" "" "$(ls "$local_guard_file" "$local_guard_unit" "$local_guard_nft_dropin" 2>/dev/null)"

exit "$fails"

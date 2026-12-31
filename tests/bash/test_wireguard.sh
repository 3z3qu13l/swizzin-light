#!/bin/bash
# WireGuard: its install, box wireguard, box test and its removal, next to a tunnel of the admin's. No key in a log nor on a command line
# shellcheck disable=SC2016,SC2329 # the text of a script and of a port, not to expand; the commands it stands in for are called by the
# scripts tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/wireguard
. /etc/swizzin/sources/functions/wireguard
# shellcheck source=sources/functions/units
. /etc/swizzin/sources/functions/units

# what the stand-ins remember: live, the config of the tunnel that runs; keys, those made; calls, every command line
dir=/root/wg
site=/etc/nginx/sites-enabled/default
wants=/etc/systemd/system/multi-user.target.wants/$wireguard_unit.service
# /etc is a copy of the server's
rm -rf /etc/wireguard "$wants" "$dbdir/wireguard" "$site" /install/.wireguard.lock
mkdir -p "$dir/bin" "${wants%/*}"
touch "$dir"/{keys,calls,installed,routes}
echo 203.0.113.7 >"$dir/own"
real_ip=$(command -v ip)

# stand_in <command>: its script on stdin
stand_in() {
    { echo '#!/bin/bash' && echo 'cd /root/wg && echo "${0##*/} $*" >>calls' && cat; } >"$dir/bin/$1"
    chmod 755 "$dir/bin/$1"
}
stand_in wg <<'EOF'
case "$1 $3" in
    genkey* | genpsk*) head -c 32 /dev/urandom | base64 | tee -a keys ;;
    pubkey*) read -r key && [[ -n $key ]] && printf %s "$key" | openssl dgst -sha256 -binary | base64 ;;
    syncconf*) [[ ! -e refuse ]] && cat "$3" >live ;;
    "show ") [[ -e live ]] ;;
    "show listen-port") sed -n 's/^ListenPort = //p' live ;;
    "show peers") sed -n 's/^PublicKey = //p' live ;;
    "show latest-handshakes") sed -n 's/^PublicKey = \(.*\)/\1\t1700000000/p' live ;;
esac
EOF
stand_in wg-quick <<'EOF'
[[ $1 == strip ]] && grep -vE '^(Address|PreUp|PostUp) ' "/etc/wireguard/$2.conf"
EOF
stand_in qrencode <<'EOF'
sed 's/^/QR /'
EOF
stand_in systemctl <<'EOF'
case "$*" in
    "-q is-active "*) [[ -e live ]] ;;
    enable*) ln -sf /none "/etc/systemd/system/multi-user.target.wants/${*: -1}.service" ;;
    start* | restart*) [[ ! -e broken ]] && nft -f /etc/wireguard/wg-swizzin.nft && wg-quick strip wg-swizzin >live ;;
    stop*) rm -f live ;;
esac
EOF
stand_in nft <<'EOF'
case "$1" in
    -f) cat "$2" >rules ;;
    list) cat rules 2>/dev/null ;;
    delete) rm -f rules ;;
esac
EOF
stand_in ss <<'EOF'
[[ -e busy && $* == *":$(cat busy)" ]] && echo UNCONN
EOF
stand_in ip <<'EOF'
case "$*" in
    "route get 1") echo "1.0.0.0 via 203.0.113.1 dev eth0 src $(cat own) uid 0" ;;
    "link add "*) [[ ! -e no-module ]] ;;
    "-4 -o addr show dev wg-swizzin") echo "5: wg-swizzin    inet $(sed -n 's/^Address = //p' /etc/wireguard/wg-swizzin.conf) scope global wg-swizzin" ;;
    "-4 route show table all match 10."*) printf '%s\n' "default via 203.0.113.1 dev eth0" "0.0.0.0/1 dev tun0" "$(cat routes)" ;;
esac
EOF
export PATH=$dir/bin:$PATH
check_installed() { grep -qx "$1" /root/wg/installed; }
apt_install() {
    local package
    # after --no-recommends
    for package in "${@:2}"; do check_installed "$package" || echo "$package" >>/root/wg/installed; done
}
apt_remove_installed() {
    local package
    [[ ! -e /root/wg/refuse-apt ]] || exit 1
    for package in "$@"; do sed -i "/^$package\$/d" /root/wg/installed; done
}
apt_dependants() { :; }
_check_dpkg_lock() { :; }
export -f check_installed apt_install apt_remove_installed apt_dependants _check_dpkg_lock

add_app() { bash /etc/swizzin/scripts/install/wireguard.sh; }
drop_app() { WIREGUARD_PURGE=$1 bash /etc/swizzin/scripts/remove/wireguard.sh; }
test_app() { bash /etc/swizzin/scripts/tests/wireguard.sh; }
box() { SWIZZIN_BOX_LOCK=1 bash /etc/swizzin/scripts/box wireguard "$@" 2>&1 | tee -a "$dir/out" && return "${PIPESTATUS[0]}"; }
# value <key> <device>, server <key>: what the config of a device, or of the server, gives it
value() { sed -n "s/^$1 = //p" "$wireguard_devices_dir/$2.conf" 2>/dev/null; }
server() { sed -n "s/^$1 = //p" "$wireguard_conf"; }
devices() { wireguard_devices | cut -d' ' -f1 | paste -sd ' '; }
# whether the tunnel that runs is the one of the config
applied() { cmp -s "$dir/live" <(wg-quick strip wg-swizzin) && echo yes || echo no; }

check "box logs and box status know its unit" "$wireguard_unit" "$(app_unit wireguard)"

touch "$dir/no-module"
check_rc "a kernel without WireGuard: refused" 1 add_app
check "and nothing is added" "" "$(cat "$dir/installed")$(ls -d /etc/wireguard /install/.wireguard.lock "$wants" 2>/dev/null)"
rm "$dir/no-module"

# a tunnel of the admin's, stopped, on the usual port
mkdir /etc/wireguard
printf '%s\n' '[Interface]' 'listenport=51820' >/etc/wireguard/wg0.conf
admin=$(sha256sum /etc/wireguard/wg0.conf)
touch "$dir/broken"
check_rc "a tunnel that does not start: the install fails" 1 add_app
check "without its lock" "" "$(ls /install/.wireguard.lock 2>/dev/null)"
key=$(server PrivateKey)
rm "$dir/broken"
check_rc "run again, it ends" 0 add_app
check "on the same key" "44 $key" "${#key} $(server PrivateKey)"
check "on the port the admin's tunnel leaves" 51821 "$(server ListenPort)"
check "its address in a /24 of its own" yes "$([[ $(server Address) =~ ^10\.[0-9]+\.[0-9]+\.1/24$ ]] && echo yes)"
check "its rules come before it is up" "nft -f $wireguard_rules" "$(server PreUp)"
check "and again after nftables empties them" 3 "$(grep -c -- "=-/usr/sbin/nft -f $wireguard_rules$" "$wireguard_nft_dropin")"
check "nothing goes through the server" "sysctl -q -w net.ipv4.conf.%i.forwarding=0" "$(server PostUp)"
check "closed to the other accounts" "700 600" "$(stat -c %a /etc/wireguard "$wireguard_conf" | paste -sd ' ')"
check "without a device" "" "$(devices)"

for name in "" ../x a/b "a b" -x a.b 'x$' "$(printf 'a\nb')" abcdefghijklmnop; do
    check_rc "not the name of a device: '$name'" 1 box add "$name"
done
check_rc "a device without a name" 1 box add
check "none is made" "" "$(devices)$(ls "$wireguard_devices_dir" 2>/dev/null)"

# the admin's own setting stays through what follows
sed -i 's/^ListenPort.*/&\nMTU = 1380/' "$wireguard_conf"
net=$(server Address)
net=${net%.*}
restarts=$(grep -c '^systemctl restart' "$dir/calls")
check_rc "a device" 0 box add phone
check_rc "another one, its name as long as can be" 0 box add abcdefghijklmno
check "each has its address" "phone $net.2,abcdefghijklmno $net.3" "$(wireguard_devices | cut -d' ' -f1,3 | paste -sd ,)"
check "and lets in no other" "$net.2/32 $net.3/32" "$(server AllowedIPs | paste -sd ' ')"
check "the tunnel has them, without a restart" "yes $restarts" "$(applied) $(grep -c '^systemctl restart' "$dir/calls")"
check "the device reaches the server alone" "$net.2/32 $net.1/32" "$(value Address phone) $(value AllowedIPs phone)"
check "at its address" 203.0.113.7:51821 "$(value Endpoint phone)"
check "the keys of both sides match" "$(value PrivateKey phone | wg pubkey) $(server PrivateKey | wg pubkey) $(value PresharedKey phone)" \
    "$(wireguard_devices | awk '$1 == "phone" {print $2}') $(value PublicKey phone) $(server PresharedKey | head -n 1)"
check "each device has its own" 2 "$(server PresharedKey | sort -u | wc -l)"
check "in files of root's only" "700 600 600 600" "$(stat -c %a "$wireguard_devices_dir" "$wireguard_devices_dir"/*.conf "$wireguard_conf" | paste -sd ' ')"
before=$(sha256sum "$wireguard_conf" "$wireguard_devices_dir/phone.conf")
check_rc "a device that is there" 1 box add phone
check "keeps its keys" "$before" "$(sha256sum "$wireguard_conf" "$wireguard_devices_dir/phone.conf")"
check "the list says when each was seen" 2 "$(box list | grep -c 'last seen 2023-11-1')"
check "no QR code out of a terminal" 0 "$(grep -c ^qrencode "$dir/calls")"
SWIZZIN_BOX_LOCK=1 script -qec "bash /etc/swizzin/scripts/box wireguard show phone" /dev/null </dev/null >"$dir/terminal"
check "on one, the config of the device" 1 "$(grep -cF "QR PrivateKey = $(value PrivateKey phone)" "$dir/terminal")"

check_rc "a device removed" 0 box remove phone
check "the tunnel no longer has it, but the other" "yes abcdefghijklmno" "$(applied) $(devices)"
check "its keys are gone" abcdefghijklmno.conf "$(ls "$wireguard_devices_dir")"
check_rc "removed again" 1 box remove phone
check_rc "shown" 1 box show phone
check_rc "a new one" 0 box add tablet
check "takes its address" "$net.2/32" "$(value Address tablet)"
touch "$dir/refuse"
before=$(cat "$wireguard_conf")
check_rc "a tunnel that refuses a device" 1 box add phone
check "keeps nothing of it" "$before" "$(cat "$wireguard_conf")$(ls "$wireguard_devices_dir/phone.conf" 2>/dev/null)"
check_rc "a removal the tunnel refuses fails" 1 box remove tablet
rm "$dir/refuse"
check_rc "and goes on when it is run again" 0 box remove tablet
check "to its end" "yes abcdefghijklmno" "$(applied) $(devices)"
rm "$wireguard_devices_dir/abcdefghijklmno.conf"
check_rc "a device whose file is gone is made again" 0 box add abcdefghijklmno
check "once" abcdefghijklmno "$(devices)"
check "the admin's setting is still there" 1380 "$(server MTU)"

# endpoint [<WIREGUARD_ENDPOINT>]: where a new device connects
endpoint() {
    WIREGUARD_ENDPOINT=$1 box add new >/dev/null
    value Endpoint new
    box remove new >/dev/null
}
echo 'server_name vpn.example.com;' >"$site"
echo "203.0.113.7 vpn.example.com" >>/etc/hosts
# getent finds no name on a machine that has no address but 127.0.0.1
"$real_ip" addr add 203.0.113.7/32 dev lo
check "the name of the main site" vpn.example.com:51821 "$(endpoint)"
sed -i 's/^203.0.113.7 vpn/198.51.100.1 vpn/' /etc/hosts
check "not one that leads elsewhere, to a proxy" 203.0.113.7:51821 "$(endpoint)"
echo 192.168.1.5 >"$dir/own"
check "but behind a NAT, where the server cannot tell" vpn.example.com:51821 "$(endpoint)"
check "which is said" 1 "$(tr -s '[:space:]' ' ' <"$dir/out" | grep -c 'cannot check that this name')"
rm "$site"
check "its private address, without a name" 192.168.1.5:51821 "$(endpoint)"
check "said too" 1 "$(tr -s '[:space:]' ' ' <"$dir/out" | grep -c '192.168.1.5, a private address')"
check "neither a name nor an address" "" "$(endpoint "a b")"
check "the one that is given" home.example.net:51821 "$(endpoint home.example.net)"
check "is kept for the next devices" home.example.net:51821 "$(endpoint)"
sed -i '/ vpn\.example\.com$/d' /etc/hosts
"$real_ip" addr del 203.0.113.7/32 dev lo

check_rc "box test passes" 0 test_app
mv "$dir/rules" "$dir/rules.gone"
check_rc "not without the rules of the tunnel" 1 test_app
mv "$dir/rules.gone" "$dir/rules"
echo "PublicKey = other" >>"$dir/live"
check_rc "nor when the tunnel lets in another device" 1 test_app
rm "$dir/live"
check_rc "nor when it is stopped" 1 test_app
systemctl start "$wireguard_unit"

touch "$dir/refuse-apt"
check_rc "apt refuses the removal" 1 drop_app yes
check "the VPN runs, with its device" "yes abcdefghijklmno /install/.wireguard.lock" "$(applied) $(devices) $(ls /install/.wireguard.lock)"
rm "$dir/refuse-apt"
check_rc "a removal that keeps the devices" 0 drop_app no
check "stops the tunnel, at boot too" "" "$( (
    ls "$dir/live" "$dir/rules" "$wireguard_rules" "$wireguard_nft_dropin" /install/.wireguard.lock
    find "$wants"
) 2>/dev/null)"
check "and leaves the admin's what it needs" "wireguard-tools $admin" "$(cat "$dir/installed") $(sha256sum /etc/wireguard/wg0.conf)"
rm /etc/wireguard/wg0.conf
: >"$dir/installed"
check_rc "installed again" 0 add_app
check "on the same key, with the same device" "$key yes abcdefghijklmno" "$(server PrivateKey) $(applied) $(devices)"
touch "$wireguard_conf.abcdef.new"
check_rc "a removal that deletes them" 0 drop_app yes
check "leaves nothing" "" "$(cat "$dir/installed")$(ls -d /etc/wireguard 2>/dev/null)$(find "$dbdir/wireguard" -type f)"

# conf_port <WIREGUARD_PORT>: the port of a new config
conf_port() {
    (WIREGUARD_PORT=$1 wireguard_conf_write) >/dev/null 2>&1 && server ListenPort
    rm -rf /etc/wireguard
}
check "the usual port" 51820 "$(conf_port)"
echo 51820 >"$dir/busy"
check "in use: the next one" 51821 "$(conf_port)"
check "the one that is given" 4500 "$(conf_port 4500)"
for port in 51820 0 65536 'a[$(touch /root/wg/ran)]'; do
    check "refused: $port" "" "$(conf_port "$port")"
done
check "nor run" "" "$(ls "$dir/ran" 2>/dev/null)"
echo "10.0.0.0/8 dev eth1" >"$dir/routes"
check "a server that uses all of 10.0.0.0/8" 192.168 "$(_wireguard_net | cut -d. -f1,2)"

check "keys were made" yes "$( (($(wc -l <"$dir/keys") > 10)) && echo yes)"
check "none is in the log, on a command line or in what box prints out of a terminal" "" "$(grep -lFf "$dir/keys" "$log" "$dir/calls" "$dir/out")"

rm -rf "$dir" "$dbdir/wireguard" "$wireguard_nft_dropin"

exit "$fails"

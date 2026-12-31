#!/bin/bash
# WireGuard removal: swizzin's tunnel only, the admin's own stay and work

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/wireguard
. /etc/swizzin/sources/functions/wireguard

# not SSH_CONNECTION, which sudo and su take away
server=$(wireguard_server)
if [[ -n $server && -n $(ss -Htn state established src "$server" 2> /dev/null) ]]; then
    echo_warn "Connections go through the VPN now, and are cut when it stops. If this session is one of them, use the server's public address instead"
fi
purge=
ask_purge wireguard "Delete the keys and the devices of WireGuard? Each device then needs a new config" && purge=1

# those the install added, but for what else needs them
packages=()
for package in $(swizdb get wireguard/packages 2> /dev/null); do
    others=$(
        apt_dependants "$package"
        [[ $package != wireguard-tools ]] || find /etc/wireguard -maxdepth 1 -name '*.conf' ! -name "$wireguard_if.conf" 2> /dev/null
    )
    if [[ -n $others ]]; then
        echo_info "${package} stays, needed by: ${others//$'\n'/ }"
    else
        packages+=("$package")
    fi
done
# first: when apt refuses, the VPN runs again
if ((${#packages[@]})); then
    apt_remove_stopped "$wireguard_unit" "${packages[@]}"
else
    systemctl stop "$wireguard_unit"
fi
# left when wg-quick could not stop it, its config deleted by hand
ip link del dev "$wireguard_if" 2> /dev/null
# not systemctl disable, which does not find the unit once its package is gone
rm -f "/etc/systemd/system/multi-user.target.wants/$wireguard_unit.service" "$wireguard_nft_dropin"
rmdir "${wireguard_nft_dropin%/*}" 2> /dev/null
systemctl daemon-reload
systemctl reset-failed "$wireguard_unit" 2> /dev/null
nft delete table inet swizzin_wireguard 2> /dev/null
rm -f "$wireguard_rules"

if [[ -n $purge ]]; then
    # .new: what a stop in the middle of a write leaves, with a key
    rm -rf "$wireguard_devices_dir" "$wireguard_conf" "$wireguard_conf".*.new
    swizdb clear wireguard/endpoint
    # apt leaves the folder when it is not empty
    check_installed wireguard-tools || rmdir /etc/wireguard 2> /dev/null
else
    echo_info "The keys and the devices stay in /etc/wireguard: a new install uses them again"
fi
swizdb clear wireguard/packages
rm /install/.wireguard.lock

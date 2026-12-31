#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/wireguard
. /etc/swizzin/sources/functions/wireguard

check_service "$wireguard_unit" || BAD=true
wireguard_up || {
    echo_warn "The interface ${wireguard_if} does not have the address and the UDP port of ${wireguard_conf}: systemctl restart ${wireguard_unit}"
    BAD=true
}
# a key of each side: nobody is let in who is not in the config, nor the other way round
if ! diff <(awk '$1 == "PublicKey" {print $3}' "$wireguard_conf" | sort) <(wg show "$wireguard_if" peers | sort) >> "$log" 2>&1; then
    echo_warn "The VPN does not let in the devices of ${wireguard_conf}, or lets in others: systemctl restart ${wireguard_unit}"
    BAD=true
fi
wireguard_guarded || {
    echo_warn "The firewall of the VPN is not loaded, the apps of the server reach your devices: systemctl restart ${wireguard_unit}"
    BAD=true
}
if [[ -n $(find "$wireguard_conf" "$wireguard_devices_dir" -perm /077 2> /dev/null) ]]; then
    echo_warn "Other accounts may read the keys of the VPN: chmod -R go= ${wireguard_conf} ${wireguard_devices_dir}"
    BAD=true
fi
while read -r device _; do
    [[ -f $wireguard_devices_dir/$device.conf ]] || {
        echo_warn "The config of ${device} is missing in ${wireguard_devices_dir}: remove the device and add it again"
        BAD=true
    }
done < <(wireguard_devices)
[[ -n $(wireguard_devices) ]] || echo_warn "The VPN has no device yet, nobody uses it: box wireguard add <name>"

evaluate_bad "wireguard"

#!/bin/bash
# WireGuard installer: a VPN from the user's devices to this server. It closes no port. It makes no device: setup.sh --unattend
# runs it with nobody there to scan the QR code, and an unused key is one more way in

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/wireguard
. /etc/swizzin/sources/functions/wireguard

# before anything changes. A try: the module may be in the kernel, or be the host's
ip link del dev "$wireguard_if-test" 2> /dev/null
if ! ip link add dev "$wireguard_if-test" type wireguard >> "$log" 2>&1; then
    echo_error "The kernel has no WireGuard, or refuses it (see $log): nothing was installed. In a container, its host must load the module (modprobe wireguard); after an update of the kernel, reboot first"
    exit 1
fi
ip link del dev "$wireguard_if-test"
wireguard_port_check
wireguard_endpoint_keep

# for box remove: those the server had before stay
apt_record_added wireguard/packages wireguard-tools qrencode
# without a kernel module to build, which wireguard-tools recommends: Debian's kernels have it
apt_install --no-recommends wireguard-tools qrencode

echo_progress_start "Configuring WireGuard"
wireguard_conf_write
systemctl enable -q "$wireguard_unit" >> "$log" 2>&1
systemctl restart "$wireguard_unit" >> "$log" 2>&1
app_must_start WireGuard "$wireguard_unit" wireguard_up
echo_progress_done "Configured WireGuard"

echo_success "WireGuard installed"
touch /install/.wireguard.lock
echo_info "Add your phone or your computer: box wireguard add <name>
A firewall, the server's own or its host's, must let UDP port $(_wireguard_setting ListenPort) in. SSH and the site stay open to the Internet, as before"

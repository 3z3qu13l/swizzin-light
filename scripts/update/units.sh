#!/bin/bash
# The units swizzin writes for the apps that run as the user, brought up to date (unit_update). ruTorrent's are in rutorrent.sh,
# swizdash's come with its releases

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/units
. /etc/swizzin/sources/functions/units

rc=0
for app in rtorrent qbittorrent filebrowserquantum; do
    [[ -f /install/.$app.lock ]] || continue
    # in a subshell: the helpers of an app stay out of the next one's
    (
        # shellcheck source=/dev/null
        . "/etc/swizzin/sources/functions/$app"
        unit_update "$app" "$("${app}_unit")"
    ) || rc=1
done
exit "$rc"

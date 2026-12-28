#!/bin/bash
# sources/functions/rtorrent: the port range of a new rTorrent
# shellcheck disable=SC2329 # the command it stands in for is called by the function tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/rtorrent
. /etc/swizzin/sources/functions/rtorrent

last=65420
# all is taken by a listener up to $last
ss() { seq 33000 "$last" | sed 's/^/LISTEN 0 128 0.0.0.0:/'; }
rtorrent_port_range
check "the only free block" "65421-65521" "$port-$portend"
last=65421
check_rc "fails when none is left" 1 rtorrent_port_range

exit "$fails"

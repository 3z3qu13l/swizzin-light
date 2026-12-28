#!/bin/bash
# The owner-only rules of the apps' local ports (local_guard_update), kept in step with their nginx confs and Jellyfin's
# settings. A server whose kernel has no nftables (some containers) gets the warning, not a failed update

#shellcheck source=sources/functions/localguard
. /etc/swizzin/sources/functions/localguard
local_guard_update || exit 0

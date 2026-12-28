#!/bin/bash
# ruTorrent installation and nginx configuration
# Author: liara
# Copyright (C) 2017 Swizzin
# Licensed under GNU General Public License v3.0 GPL-3 (in short)
#
#   You may copy, distribute and modify the software as long as you track
#   changes/dates in source files. Any modifications to our software
#   including (via compiler) GPL-licensed code must also be made available
#   under the GPL along with build & install instructions.

#shellcheck source=sources/functions/php
. /etc/swizzin/sources/functions/php
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/rutorrent
. /etc/swizzin/sources/functions/rutorrent

if [[ ! -f /install/.rutorrent.lock ]]; then
    rutorrent_install
    # the PHP modules it installed
    restart_php_fpm
fi
rutorrent_user_config
rutorrent_perms
# before nginx sends anything there
rutorrent_php || exit 1
rutorrent_nginx_config || exit 1
_rutorrent_user_dirs || exit 1
touch /install/.rutorrent.lock

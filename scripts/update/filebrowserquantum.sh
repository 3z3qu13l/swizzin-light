#!/bin/bash
# FileBrowser Quantum: its nginx conf keeps the site password from it, and it no longer opens with the master's

rc=0
if [[ -f /install/.filebrowserquantum.lock ]]; then
    #shellcheck source=sources/functions/nginx
    . /etc/swizzin/sources/functions/nginx
    #shellcheck source=sources/functions/filebrowserquantum
    . /etc/swizzin/sources/functions/filebrowserquantum
    if ! grep -qsF swizzin_authorization /etc/nginx/apps/filebrowserquantum.conf; then
        if bash /etc/swizzin/scripts/nginx/filebrowserquantum.sh; then nginx_reload; else rc=1; fi
    fi
    fbq_leave_master || rc=1
fi
exit "$rc"

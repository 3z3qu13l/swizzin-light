#!/bin/bash
# FileBrowser Quantum remover

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/filebrowserquantum
. /etc/swizzin/sources/functions/filebrowserquantum

user=$(_get_master_username)
remove_app filebrowserquantum "FileBrowser Quantum" "users, shares and settings" "/home/${user}/.config/filebrowserquantum" "$user" \
    /opt/filebrowserquantum
if [[ ! -d /home/${user}/.config/filebrowserquantum ]]; then
    rm -f "$fbq_info"
elif [[ -f $fbq_info ]]; then
    echo_info "Its password stays in ${fbq_info}"
fi

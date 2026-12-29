#!/bin/bash
# FileBrowser Quantum: nginx limits its login too, no longer the setup of its second factor only. That line alone: what the admin
# added to the conf stays

conf=/etc/nginx/apps/filebrowserquantum.conf
if [[ -f /install/.filebrowserquantum.lock ]] && grep -qsF 'api/auth/otp/generate {' "$conf"; then
    #shellcheck source=sources/functions/nginx
    . /etc/swizzin/sources/functions/nginx
    nginx_edit_confs "the limit of FileBrowser Quantum's login" "$conf" -- \
        sed -i -e 's#api/auth/otp/generate {#api/auth/(login|otp/|password/) {#' \
        -e 's/# setting up the second factor takes the password, without.*/# what takes the password, which it limits too/' "$conf" &&
        nginx_reload
fi

#!/bin/bash
# FileBrowser Quantum: nginx limits its login too, no longer the setup of its second factor only, and closes its WebDAV. Those lines
# alone: what the admin added to the conf stays

conf=/etc/nginx/apps/filebrowserquantum.conf
if [[ -f /install/.filebrowserquantum.lock && -f $conf ]] &&
    { grep -qF 'api/auth/otp/generate {' "$conf" || ! grep -qF 'location /filebrowserquantum/dav/ {' "$conf"; }; then
    #shellcheck source=sources/functions/nginx
    . /etc/swizzin/sources/functions/nginx

    # _fbq_conf_edit: writes these lines, the WebDAV ones where scripts/nginx/filebrowserquantum.sh has them
    function _fbq_conf_edit() {
        sed -i -e 's#api/auth/otp/generate {#api/auth/(login|otp/|password/) {#' \
            -e 's/# setting up the second factor takes the password, without.*/# what takes the password, which it limits too/' "$conf" || return 1
        ! grep -qF 'location /filebrowserquantum/dav/ {' "$conf" || return 0
        sed -i '/^[[:space:]]*location \/filebrowserquantum\/ {/a\
    # WebDAV, its files as a network drive: another way in, which swizzin leaves closed\
    location /filebrowserquantum/dav/ {\
        return 404;\
    }\
' "$conf"
    }
    nginx_edit_confs "the limit of FileBrowser Quantum's login and its closed WebDAV" "$conf" -- _fbq_conf_edit && nginx_reload
fi

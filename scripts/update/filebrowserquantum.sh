#!/bin/bash
# FileBrowser Quantum: nginx limits its login too, no longer the setup of its second factor only, closes its WebDAV and keeps the
# site's password from it. Those lines alone: what the admin added to the conf stays. And it no longer opens with the master's

rc=0
conf=/etc/nginx/apps/filebrowserquantum.conf
if [[ -f /install/.filebrowserquantum.lock ]]; then
    #shellcheck source=sources/functions/nginx
    . /etc/swizzin/sources/functions/nginx
    #shellcheck source=sources/functions/filebrowserquantum
    . /etc/swizzin/sources/functions/filebrowserquantum

    # _fbq_conf_edit: writes these lines, those it lacks where scripts/nginx/filebrowserquantum.sh has them
    # shellcheck disable=SC2329 # run by nginx_edit_confs
    function _fbq_conf_edit() {
        sed -i -e 's#api/auth/otp/generate {#api/auth/(login|otp/|password/) {#' \
            -e 's/# setting up the second factor takes the password, without.*/# what takes the password, which it limits too/' "$conf" || return 1
        if ! grep -qF 'location /filebrowserquantum/dav/ {' "$conf"; then
            sed -i '/^[[:space:]]*location \/filebrowserquantum\/ {/a\
    # WebDAV, its files as a network drive: another way in, which swizzin leaves closed\
    location /filebrowserquantum/dav/ {\
        return 404;\
    }\
' "$conf" || return 1
        fi
        ! grep -qF swizzin_authorization "$conf" || return 0
        # shellcheck disable=SC2016 # nginx's variable, written as it is
        sed -i '/^[[:space:]]*include \/etc\/nginx\/snippets\/proxy-app.conf;/a\
    # its own tokens, not the site password (nginx_login_zone)\
    proxy_set_header Authorization $swizzin_authorization;' "$conf"
    }
    if [[ -f $conf ]] && { grep -qF 'api/auth/otp/generate {' "$conf" || ! grep -qF 'location /filebrowserquantum/dav/ {' "$conf" ||
        ! grep -qF swizzin_authorization "$conf"; }; then
        if nginx_edit_confs "the protections of FileBrowser Quantum's login" "$conf" -- _fbq_conf_edit; then nginx_reload; else rc=1; fi
    fi
    fbq_leave_master || rc=1
fi
exit "$rc"

#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/vsftpd
. /etc/swizzin/sources/functions/vsftpd

check_service "vsftpd" || BAD=true
check_port "21" || BAD=true
check_f2b_jails vsftpd || BAD=true
if [[ -d $vsftpd_guest_dir ]] && { vsftpd_guest_clash >> "$log" || ! vsftpd_guest_locked; }; then
    echo_warn "The FTP guest cannot open its folders, is not locked in them, or replaces settings of vsftpd: box ftp-guest add says which, box ftp-guest remove takes it away"
    BAD=true
fi

evaluate_bad "vsftpd"

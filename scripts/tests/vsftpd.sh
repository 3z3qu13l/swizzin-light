#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/vsftpd
. /etc/swizzin/sources/functions/vsftpd

check_service "vsftpd" || BAD=true
check_port "$(vsftpd_port)" || BAD=true
# ftp_login [<curl option>...]: logs in as the user, whose password also opens SSH and sudo
ftp_login() {
    _curl_user_config "$(_get_master_username)" | curl -sk --connect-timeout 10 --max-time 30 -o /dev/null -K - "$@" "ftp://127.0.0.1:$(vsftpd_port)/"
}
ftp_login --ssl-reqd || {
    echo_warn "vsftpd does not take your login over TLS"
    BAD=true
}
# 67: the login is refused
ftp_login
if (($? != 67)); then
    echo_warn "vsftpd takes your login without TLS, or gives no clear answer: force_local_logins_ssl=YES and force_local_data_ssl=YES go in /etc/vsftpd.conf"
    BAD=true
fi
check_f2b_jails vsftpd || BAD=true
[[ ! -f $vsftpd_f2b_jail ]] || f2b_jail_has_ports "$vsftpd_f2b_jail" "$(vsftpd_port)" || BAD=true
if [[ -d $vsftpd_guest_dir ]] && { vsftpd_guest_clash >> "$log" || ! vsftpd_guest_locked; }; then
    echo_warn "The FTP guest cannot open its folders, is not locked in them, or replaces settings of vsftpd: box ftp-guest add says which, box ftp-guest remove takes it away"
    BAD=true
fi

evaluate_bad "vsftpd"

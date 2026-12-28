#!/bin/bash
# sources/functions/vsftpd: the FTP guest, its password, and the refusal of one that is not locked in its folders
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/vsftpd
. /etc/swizzin/sources/functions/vsftpd

# /etc is a copy of the server's, which may have a guest
userdel ftpguest 2>/dev/null
rm -rf "$vsftpd_guest_dir" "$vsftpd_guest_dropin"
echo pam_service_name=vsftpd >/etc/vsftpd.conf
folder=/home/master1/torrents/rtorrent
mkdir -p "$folder"
chown master1 "$folder"
# vsftpd runs, and its starts are counted
systemctl() {
    [[ $* != "is-active vsftpd" ]] || echo active
    [[ $* != "cat vsftpd" ]] || printf 'ExecStart=%s\n' "/usr/sbin/vsftpd /etc/vsftpd.conf" "" "${start_command:-$(sed -n 's/^ExecStart=//p' "$vsftpd_guest_dropin" 2>/dev/null | tail -n 1)}"
    [[ $* != "restart vsftpd" ]] || { echo >>/root/restarts && return "$start"; }
}
apt_install() { :; }
apt_remove_installed() { :; }
# a vsftpd whose guest logs in until its access ends, gets these exit codes of curl for an upload in the downloads, a second one of
# the same name in its own folder, a deletion there and for /etc/passwd
curl() {
    local end sent="/home/master1/torrents/guest-uploads/.swizzin-test"
    cat >/dev/null
    end=$(field shadow 8)
    [[ -z $end || $end -gt $(($(date +%s) / 86400)) ]] || return 67
    if [[ $* == *"-T "*guest-uploads* ]]; then
        [[ ! -e $sent ]] || return "$again"
        runuser -u ftpguest -- touch "$sent"
        return
    fi
    [[ $* != *DELE* ]] || return "$delete"
    [[ $* != *"-T "* ]] || return "$downloads"
    [[ $* != *etc/passwd* ]] || return "$outside"
}
field() { getent "$1" ftpguest | cut -d: -f"$2"; }
# in a subshell: it exits when it fails
add() { (vsftpd_guest_add "$@"); }
# with a vsftpd that refuses it nothing
still_in() { (
    curl() { cat >/dev/null; }
    vsftpd_guest_locked
); }

start=0 downloads=25 outside=9 again=25 delete=21
check_rc "the guest is made" 0 add
check "locked in its folders, whatever vsftpd.conf says" "guest_enable=NO local_root=/run/vsftpd/guest write_enable=NO" \
    "$(grep -E '^(local_root|guest_enable|write_enable)=' /etc/vsftpd-guest/users/ftpguest | sort | xargs)"
check "which vsftpd shows read-only" 2 "$(grep -c '^BindReadOnlyPaths=-/home/master1/torrents/' "$vsftpd_guest_dropin")"
check "without a system password, so no SSH" "!" "$(field shadow 2)"
check "nor a shell" /usr/sbin/nologin "$(field passwd 7)"
check "its password files are root's only" "600 600" "$(stat -c %a /root/.ftpguest.info /etc/vsftpd-guest/passwd | xargs)"
password=$(cut -d: -f2- /root/.ftpguest.info)
hash=$(cut -d: -f2 /etc/vsftpd-guest/passwd)
check "the file for vsftpd holds its hash" "$hash" "$(openssl passwd -6 -salt "$(cut -d'$' -f3 <<<"$hash")" -stdin <<<"$password")"
check_rc "made again" 0 add
check "it keeps its password" "$password" "$(cut -d: -f2- /root/.ftpguest.info)"
check "without a limit" "" "$(field shadow 8)$(grep ExecStartPost "$vsftpd_guest_dropin")"
runuser -u ftpguest -- sleep 60 &
sleep 1
check_rc "a new password" 0 vsftpd_guest_password New-pw
wait $!
check "ends the sessions open, which ignore SIGTERM" 137 "$?"
check "is the one kept" ftpguest:New-pw "$(cat /root/.ftpguest.info)"

# sent as the guest does: a file, and one in a folder of its own
uploads=/home/master1/torrents/guest-uploads
chown master1 /home/master1/torrents
# the way in that the bind mount of vsftpd gives it
chmod 755 /home/master1
today=$(($(date +%s) / 86400))
setting() { grep -cx "$1" /etc/vsftpd-guest/users/ftpguest; }
check_rc "a guest that may upload, for 7 days" 0 add 7 1
check "has 7 whole days" $((today + 8)) "$(field shadow 8)"
check "its sessions are cut then" "@$(((today + 8) * 86400))" "$(sed -n 's/^ExecStartPost=.*--collect .*--on-calendar=\(\S*\) .*pkill -KILL -u ftpguest$/\1/p' "$vsftpd_guest_dropin")"
check "its folder is the user's, closed to the others" "master1 rwx ---" "$(stat -c %U "$uploads") $(getfacl -cp "$uploads" 2>/dev/null | sed -n 's/^user:ftpguest:\|^other::// p' | xargs)"
check "the only one vsftpd shows writable" "BindPaths=-$uploads:/run/vsftpd/guest/guest-uploads" "$(grep '^BindPaths' "$vsftpd_guest_dropin")"
for option in anon_other_write_enable=NO virtual_use_local_privs=NO chown_uploads=NO force_anon_data_ssl=YES; do
    check "with $option, whatever vsftpd.conf says" 1 "$(setting "$option")"
done
check "nothing of the check stays" "" "$(ls -A "$uploads")"
runuser -u ftpguest -- mkdir "$uploads/dir"
runuser -u ftpguest -- touch "$uploads/file" "$uploads/dir/file"
check_rc "the user changes what it sent" 0 runuser -u master1 -- truncate -s 1 "$uploads/file"
check_rc "and deletes it" 0 runuser -u master1 -- rm "$uploads/dir/file"
check_rc "made again without options" 0 add
check "it keeps its uploads and its limit" "1 $((today + 8))" "$(setting write_enable=YES) $(field shadow 8)"
check_rc "another limit" 0 add 1
check "replaces the first" "$((today + 2)) 1" "$(field shadow 8) $(grep -c ExecStartPost "$vsftpd_guest_dropin")"
chage -E "$today" ftpguest
check_rc "once its access has ended, it is refused, as it should" 0 vsftpd_guest_locked
check_rc "one that still logs in is not" 1 still_in
check_rc "made again without a limit, it is not opened" 1 add
check "nor taken away" "ftpguest $today" "$(field passwd 1) $(field shadow 8)"
check_rc "with one, it is" 0 add 1
runuser -u ftpguest -- mkdir "$uploads/.swizzin-test"
check_rc "a folder of the guest's in the way of the check" 0 vsftpd_guest_locked
runuser -u master1 -- mv "$uploads/file" /home/master1/moved
vsftpd_guest_remove
check "its files stay, the user's, one they moved included" "master1 master1" "$(stat -c %U /home/master1/moved "$uploads/dir" | xargs)"
check "in a folder closed to its next account" "" "$(getfacl -cnp "$uploads" 2>/dev/null | grep -E "^user:[0-9]")"
rm -r "$uploads"
again=0
check_rc "a guest that replaces a file is refused" 1 add "" 1
again=25 delete=0
check_rc "one that deletes too" 1 add "" 1
delete=21
check "their empty folder goes" "" "$(ls -d "$uploads" 2>/dev/null)"
runuser -u master1 -- ln -s /root "$uploads"
check_rc "an upload folder that is a link to one of root's" 1 add "" 1
ln -sfn /home/master1 "$uploads"
check_rc "nor one to the user's home" 1 add "" 1
rm "$uploads"
check_rc "back to a guest that reads" 0 add
check "without uploads" "0 0" "$(setting write_enable=YES) $(grep -c '^BindPaths' "$vsftpd_guest_dropin")"

left() {
    find /etc /root -path '*vsftpd-guest*' -not -path '/etc/swizzin/*' -o -name swizzin-guest.conf -o -name .ftpguest.info
    field passwd 1
}
outside=0
check_rc "a guest that reads /etc/passwd is refused" 1 add
check "and nothing of it stays" "" "$(left)"
outside=9 downloads=0
check_rc "one that writes too" 1 add
check "nor of that one" "" "$(left)"
downloads=25 start=1
rm -f /root/restarts
check_rc "a vsftpd that does not start with it" 1 add
check "is started again without it" "2 " "$(wc -l </root/restarts) $(left)"
start=0
rm -r "$folder"
ln -s /root "$folder"
check_rc "a folder replaced by a link to one of root's" 1 add
check "nor of that one either" "" "$(left)"
rm "$folder"
install -d -o master1 "$folder"

echo local_root=/srv >>/etc/vsftpd.conf
check_rc "a folder of the admin's for the logins" 0 add
start_command="/usr/sbin/vsftpd /etc/strict.conf"
check_rc "a start command of the admin's, which the guest would replace" 1 add
start_command=
check "the guest is locked in whatever is added to vsftpd.conf later" 1 "$(grep -c -- '-ochroot_local_user=NO -ochroot_list_enable=YES' "$vsftpd_guest_dropin")"
echo "  chroot_local_user=YES" >>/etc/vsftpd.conf
check_rc "a setting the guest would replace" 1 add
check "leaves the guest there was" ftpguest "$(field passwd 1)"
userdel ftpguest
check_rc "an account deleted by hand" 0 vsftpd_guest_remove
check "the rest goes too" "" "$(left)"
echo pam_service_name=vsftpd >/etc/vsftpd.conf

useradd -M -d /home/other ftpguest
check_rc "an account of that name that is not swizzin's" 1 add
vsftpd_guest_remove
check "is not deleted" /home/other "$(field passwd 6)"
userdel ftpguest

exit "$fails"

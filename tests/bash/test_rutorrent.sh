#!/bin/bash
# sources/functions/rutorrent: the master's folders are theirs only, and so is the profile box remove kept for them
# shellcheck disable=SC2016,SC2329 # PHP, as text; the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/php
. /etc/swizzin/sources/functions/php
# shellcheck source=sources/functions/rutorrent
. /etc/swizzin/sources/functions/rutorrent

r=/srv/rutorrent
me=$r/share/users/master1
systemctl() { :; }
restart_php_fpm() { :; }
mkdir -p "$r"/{plugins,conf/users,share}

check_rc "the master's conf" 0 rutorrent_user_config
check "their rTorrent" 1 "$(grep -cF 'unix:///var/run/master1/.rtorrent.sock' "$r/conf/users/master1/config.php")"
check "not written twice" "" "$(
    before=$(stat -c %y "$r"/conf/users/*/*)
    rutorrent_user_config
    diff <(echo "$before") <(stat -c %y "$r"/conf/users/*/*)
)"
# swizzin's settings, in a file of their own
mkdir -p "$r/conf"
conf=$r/conf/config.php
echo '<?php $theirs = "own"; require("config.local.php");' >/srv/own.php
rutorrent_git() { cat /srv/own.php; }
rutorrent_php_restart() { echo restarted >>/srv/restarts; }
# settings: what ruTorrent reads
settings() { (cd "$r/conf" && php -r 'require "config.php"; echo $theirs ?? "", " ", $enableCSRFCheck ?? "no check", " ", decoct($profileMask ?? 0), " ", $log_file ?? "";'); }
former='<?php $theirs = "former";'
# shellcheck disable=SC2034 # read by the function
rutorrent_former_config=$(tr -d '[:space:]' <<<"$former" | sha256sum | cut -d ' ' -f 1)
printf '\n%s\n\n' "${former/ /$'\t'}" >"$conf"
check_rc "swizzin's settings are written" 0 rutorrent_config
check "over ruTorrent's own, back in place of the former copy" "own 1 770 /var/log/rutorrent/errors-root.log" "$(settings | tail -n 1)"
check "its PHP reads them" restarted "$(cat /srv/restarts)"
rutorrent_config
check "once" restarted "$(cat /srv/restarts)"
: >"$conf"
rutorrent_config
check "one a full disk left empty is made again" "own 1" "$(settings | cut -d ' ' -f 1,2)"
mv "$conf" /srv/moved.php
rutorrent_config
check "and one that is missing, as it was" "" "$(diff "$conf" /srv/own.php)"
echo '<?php $theirs = "changed"; $enableCSRFCheck = true;' >"$conf"
rutorrent_config
check "a file the admin changed stays" "changed 1 0 " "$(settings)"
echo "$former" >"$conf"
echo '<?php $theirs = "own";' >/srv/own.php
rutorrent_config
check "and the former copy, with a ruTorrent that would not read them" "former no check 0 " "$(settings)"
: >"$conf"
check_rc "which cannot make a missing one" 1 rutorrent_config
# shellcheck source=sources/functions/rutorrent
. /etc/swizzin/sources/functions/rutorrent

# who could enter the profile when its folders were made, and what was given to the master last
made=$(mktemp)
bin=$(mktemp -d)
printf '#!/bin/sh\necho "$@" >>%s\nexec %s "$@"\n' "$bin/log" "$(command -v chown)" >"$bin/chown"
chmod 755 "$bin/chown"
install() {
    command install "$@" || return
    [[ $* != *share/users/master1* ]] || stat -c '%U %a' "$me" >>"$made"
}
PATH=$bin:$PATH _rutorrent_user_dirs
unset -f install
check "a profile is root's until it is whole" "root 700" "$(cat "$made")"
check "then given to the master, its top folder last" "-h master1:master1 ./master1" "$(grep '^-h master1:' "$bin/log" | tail -n 1)"
rm -rf "$made" "$bin"
check "all of it, closed" "master1 700,master1 700,master1 700,master1 700" "$(stat -c '%U %a' "$me"{,/settings,/torrents,/tmp} | paste -sd ,)"
# opens <user> <path>: yes when the user reads or writes it
opens() { if _test_as "$1" -r "$2" || _test_as "$1" -w "$2"; then echo yes; else echo no; fi; }
for path in "$me" "$r/conf/users/master1" /var/log/rutorrent/errors-master1.log; do
    check "the master opens $path, another account does not" "yes no" "$(opens master1 "$path") $(opens user1 "$path")"
done
check "they only read their conf" no "$(_test_as master1 -w "$r/conf/users/master1/config.php" && echo yes || echo no)"
check "and cannot put a link in place of their profile" no "$(_test_as master1 -w "$r/share/users" && echo yes || echo no)"

# box update writes ruTorrent's nginx conf again: the admin's access rules stay
rutorrent_nginx_conf=/etc/nginx/apps/rutorrent.conf
check "requests go to the master's PHP, as them, without the password" "unix:/run/swizzin-rutorrent/master1.sock; HTTP_AUTHORIZATION \"\"; REMOTE_USER master1;" \
    "$(_rutorrent_nginx_conf | grep -oE 'unix:.*|HTTP_AUTHORIZATION.*|REMOTE_USER.*' | paste -sd ' ')"
_rutorrent_nginx_conf | sed -e '/fastcgi_max_temp_file_size/d' -e '/^  auth_basic "/i\  satisfy all;\n  allow 192.0.2.1;\n  deny all;' \
    -e 's|^  auth_basic_user_file .*|  auth_basic_user_file /etc/nginx/other;|' >"$rutorrent_nginx_conf"
nginx_config_ok() { true; }
_rutorrent_nginx_write >/dev/null
check "the access rules of the admin stay" "satisfy all; allow 192.0.2.1; deny all; auth_basic_user_file /etc/nginx/other;" \
    "$(awk '/^  (satisfy|allow|deny|auth_basic_user_file) / {sub(/^ */, ""); l[$1] = $0} END {print l["satisfy"], l["allow"], l["deny"], l["auth_basic_user_file"]}' "$rutorrent_nginx_conf")"
check "with the new line, and no copy to compare" "1 no" "$(grep -c max_temp "$rutorrent_nginx_conf") $([[ -e $rutorrent_nginx_conf.bak ]] && echo yes || echo no)"
before=$(cat "$rutorrent_nginx_conf")
check_rc "nothing to do the next time" 1 rutorrent_nginx_needed
_rutorrent_nginx_write >/dev/null
check "the same conf again" "$before" "$(cat "$rutorrent_nginx_conf")"

: >"$rutorrent_nginx_conf"
check_rc "a conf a full disk left empty" 0 rutorrent_nginx_needed
_rutorrent_nginx_write >/dev/null
check "is written again, and no copy kept" "$(_rutorrent_nginx_conf) no" "$(cat "$rutorrent_nginx_conf") $([[ -e $rutorrent_nginx_conf.bak ]] && echo yes || echo no)"

# a profile box remove kept, whose number another account has now
rm -rf "$me"
mkdir -p "$me/settings" /srv/system
echo "root's" >/srv/system/file
echo "kept" >"$me/settings/file"
ln -s /srv/system/file "$me/link"
ln /srv/system/file "$me/hard"
chown -Rh user2: "$me/settings" "$me/link"
chown user2: "$me"
check_rc "it goes to the master" 0 _rutorrent_user_dirs
check "with its files" "master1 master1" "$(stat -c %U "$me" "$me/settings/file" | paste -sd ' ')"
check "not a file of the system behind a link, soft or hard" root "$(stat -c %U /srv/system/file)"

# shellcheck disable=SC2034 # read by the function: on the disk of /srv, as on a server, where mv keeps the folders
rutorrent_kept=/srv/kept
# shellcheck disable=SC2034 # read by the function
RUTORRENT_PURGE=no
check_rc "box remove keeps the profile" 0 rutorrent_keep_profiles
check "for root only" "700 root" "$(stat -c '%a %U' /srv/kept)"
check "with its files" kept "$(cat /srv/kept/master1/settings/file)"

# box update installs again the plugins whose commit or patch changed, those there only
(
    rutorrent_plugin_install() { echo "$1"; }
    mkdir -p "$r/plugins/"{filemanager,ratiocolor}
    _rutorrent_plugin_id ratiocolor >"$r/plugins/ratiocolor/.swizzin-version"
    check "a plugin of another version" filemanager "$(rutorrent_plugins_update | grep -v Updating)"
    rm -rf "$r/plugins/"{filemanager,ratiocolor}
    mkdir -p "$r/plugins/old" /srv/new
    touch /srv/new/new "$r/plugins/old/old"
    _rutorrent_swap old /srv/new
    check "a plugin replaced" "new old" "$(ls "$r/plugins/old") $(ls /srv/new.old)"
    check_rc "one whose new copy is missing" 1 _rutorrent_swap old /srv/nowhere
    check "stays" new "$(ls "$r/plugins/old")"
    # make <file> <folder>: a new version, whose files only root reads
    make() { mkdir "$2" && (umask 077 && touch "$2/$1") && [[ $1 != cut ]]; }
    check_rc "one made aside" 0 _rutorrent_put old make next
    check "takes its place, readable by all" "next 644" "$(ls "$r/plugins/old") $(stat -c %a "$r/plugins/old/next")"
    check_rc "one that is cut" 1 _rutorrent_put old make cut
    check "leaves it, and nothing beside" "next " "$(ls "$r/plugins/old") $(compgen -G '/srv/tmp.*')"
    rm -rf "$r/plugins/old" /srv/new.old
    exit "$fails"
) || fails=1

# back at the next install, on the disk of /srv then on another one (/root is a mount of its own here), where mv copies.
# owner <path>: who has it, and none when it is not there
owner() { stat -c %U "$1" 2>/dev/null || echo none; }
# rutorrent_install, without its downloads
install_again() (
    for f in apt_install rutorrent_plugin_confs rutorrent_plugin_install rutorrent_club_quickbox rutorrent_config git; do
        eval "$f() { :; }"
    done
    rutorrent_geoip_wanted() { false; }
    check_installed() { false; }
    get_candidate_version() { [[ -n $no_rar ]] || echo 7.01; }
    rutorrent_install
)
for kept in /srv/kept /root/kept; do
    [[ $kept == "$rutorrent_kept" ]] || mv "$rutorrent_kept" "$kept"
    rutorrent_kept=$kept
    echo "== kept in $kept"
    chown -Rh user2: "$kept/master1/settings"
    chown user2: "$kept/master1"
    # an install that stopped after it made an empty one
    rm -rf "$r/share/users"
    _rutorrent_user_dirs

    check_rc "a removal before it is back" 0 rutorrent_keep_profiles
    check "leaves it" kept "$(cat "$kept/master1/settings/file")"

    mv() { return 1; }
    check_rc "an install that cannot put it back fails" 1 _rutorrent_take_back
    unset -f mv
    check "and leaves it" kept "$(cat "$kept/master1/settings/file")"

    no_rar=1
    check_rc "an install without rar in apt fails" 1 install_again
    check "and leaves it too" kept "$(cat "$kept/master1/settings/file")"
    no_rar=

    # its clone is already there
    check_rc "the next one puts it back" 0 install_again
    check "in place of the empty one" "kept none none" "$(cat "$me/settings/file") $(owner "$kept") $(owner "$kept.old")"
    check "root's, whoever has the number it had" "root root" "$(owner "$me") $(owner "$me/settings/file")"
    _rutorrent_user_dirs
    check "then the master's" "master1 master1" "$(owner "$me") $(owner "$me/settings/file")"

    check_rc "box remove keeps it again" 0 rutorrent_keep_profiles
    check "whole" "kept none" "$(cat "$kept/master1/settings/file") $(owner "$r/share/users")"
done

# stopped between the two renames, on another disk: both are whole, and the next one starts again
mkdir -p "$r/share/users"
mv() { [[ $* != *"$rutorrent_kept.old" ]] && command mv "$@"; }
check_rc "a move stopped before its end" 1 _rutorrent_take_back
unset -f mv
check "both whole" "kept kept" "$(cat "$rutorrent_kept/master1/settings/file") $(cat "$me/settings/file")"
check_rc "done by the next one" 0 _rutorrent_take_back
check "whole" "kept none" "$(cat "$me/settings/file") $(owner "$rutorrent_kept")"

# to another disk, cp goes by path: it starts once the master can no longer change the tree
cp() {
    owner "$me/settings"
    stat -c %a "$r" "$me"
    command cp "$@"
} >>/srv/cp.log
_rutorrent_user_dirs
check_rc "box remove to another disk" 0 rutorrent_keep_profiles
unset -f cp
check "copies what is root's, and closed" "root 700 700" "$(paste -sd ' ' /srv/cp.log)"

# an install that did not take it back, and a new one used since: a removal deletes neither
_rutorrent_user_dirs
echo "new" >"$me/settings/file"
check_rc "box remove with a copy never used again" 0 rutorrent_keep_profiles
check "keeps the last one" new "$(cat "$rutorrent_kept/master1/settings/file")"
check "and the former one" kept "$(cat "$rutorrent_kept".*/master1/settings/file)"

rm -rf "$rutorrent_kept"*
mkdir -p "$r/share/users"
check_rc "box remove before the profile is made" 0 rutorrent_keep_profiles

# shellcheck disable=SC2034 # read by the function
RUTORRENT_PURGE=yes
mkdir -p "$r/share/users"
check_rc "box remove, when asked, deletes it" 0 rutorrent_keep_profiles
check "every copy" "" "$(compgen -G "$rutorrent_kept*")"

exit "$fails"

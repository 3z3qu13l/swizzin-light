#!/bin/bash
# sources/functions/users: names, passwords, and what root reads and writes in a user's home
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

check "the one user, for swizdash" "master1" "$(_get_user_list)"
info=/root/.master.info
chmod 644 "$info"
check_rc "the password file is written again" 0 _write_info master1 "New:one"
check "for root only, a password with a colon read whole" "600 New:one" "$(stat -c %a "$info") $(_get_user_password master1)"
sync() { return 1; }
check_rc "a full disk" 1 _write_info master1 lost
unset -f sync
check "leaves the last one, and nothing beside it" "New:one 1" "$(_get_user_password master1) $(find /root -maxdepth 1 -name '.master.info*' | wc -l)"
check_rc "no password for another account" 1 _get_user_password www-data
_write_info master1 "Master-pw"

for port in 1 8080 65535; do check_rc "port $port" 0 _valid_port "$port"; done
# shellcheck disable=SC2016 # a command hidden in a value, as text
for port in "" 0 65536 99999 -1 80a "80 81" 'x[$(id)]'; do check_rc "not a port: '$port'" 1 _valid_port "$port"; done

# username_check, without a terminal: it ends the script on a refused name
_no_terminal() { return 0; }
groupadd somegroup 2>/dev/null
mkdir -p /run/swizzin-test-run
for name in good good-name _x a1; do
    # shellcheck disable=SC2030,SC2034 # read by username_check
    check_rc "user name $name" 0 eval "(user=$name; username_check)"
done
for name in root www-data Upper 1first "two words" 'a$' ../x x/y somegroup nginx jellyfin aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa swizzin-test-run; do
    # shellcheck disable=SC2030,SC2031,SC2034 # read by username_check
    check_rc "refused user name $name" 1 eval "(user='$name'; username_check)"
done
rmdir /run/swizzin-test-run

# password_check, without a terminal: it ends the script on a refused password
cracklib-check() { while read -r word; do if [[ $word == weak ]]; then echo "$word: it is too short"; else echo "$word: OK"; fi; done; }
# checked <password> [<SKIPCRACKLIB>]
checked() (
    # shellcheck disable=SC2030,SC2034 # read by password_check
    user=master1 pass=$1 SKIPCRACKLIB=$2
    password_check >/dev/null 2>&1
    # shellcheck disable=SC2031 # set above
    echo "$pass"
)
check "a password that is accepted" "Good pass" "$(checked "Good pass")"
check "a weak one is refused" "" "$(checked weak)"
check "unless cracklib is skipped" weak "$(checked weak true)"
# shellcheck disable=SC2030,SC2031,SC2034 # read by password_check
check "which says so, for a weak one only" "1 0" "$(user=master1 pass=weak SKIPCRACKLIB=true && password_check | grep -c 'weak (it is too short)') $(user=master1 pass=Good SKIPCRACKLIB=true && password_check | grep -c weak)"
check "a colon is refused all the same" "" "$(checked "a:b" true)"
check "a space at an end too, not in the middle" "- - - in side" "$(printf '%s ' "$(checked " a" true)-" "$(checked "a " true)-" "$(checked $'a\t' true)-")$(checked "in side" true)"
check "none, and nobody to ask" "" "$(checked "")"

home=/home/user1
echo "root's" >/root/secret
chmod 644 /root/secret
echo "old" | _as_user user1 tee "$home/conf" >/dev/null
_as_user user1 chmod 600 "$home/conf"
_rewrite_file user1 "$home/conf" sed 's/old/new/'
check "a user's file is rewritten" "new 600 user1" "$(cat "$home/conf") $(stat -c '%a %U' "$home/conf")"
_rewrite_file user1 "$home/conf" sed d
check "a filter that prints nothing changes nothing" "new" "$(cat "$home/conf")"
# read in part, then an error, as on a disk that fails
_as_user() { if [[ $2 == cat ]]; then echo half && return 1; else (cd / && runuser -u "$1" -- "${@:2}"); fi; }
check_rc "a file that cannot be read whole" 1 _rewrite_file user1 "$home/conf" cat
check "is not written" "new" "$(cat "$home/conf")"
echo "  port: 2" | _keep_user_conf user1 "$home/conf" port >/dev/null
check "kept settings that cannot be read whole are copied aside" "new" "$(cat "$home/conf.kept")"
# shellcheck source=sources/functions/users
. /etc/swizzin/sources/functions/users
echo "new" | _write_user_file user1 "$home/conf"
_as_user user1 ln -sf /root/secret "$home/conf"
_rewrite_file user1 "$home/conf" sed "s/root's/taken/"
echo 'mine' | _as_user user1 tee "$home/.bash_login" >/dev/null
_home_startup user1
check "what a login reads is there" "" "$(for f in .bashrc .profile .bash_profile .inputrc $home_startup_files $home_startup_dirs; do [[ -e $home/$f ]] || echo "$f"; done)"
check "a login reads what it did" ". ~/.bash_login user1" "$(cat "$home/.bash_profile") $(stat -c %U "$home/.bash_profile")"
echo 'own' | _as_user user1 tee "$home/.bash_profile" >/dev/null
_home_startup user1
check "the user's own file stays" own "$(cat "$home/.bash_profile")"

echo 'theirs' | _as_user user1 tee "$home/app.conf" >/dev/null
_set_aside user1 "$home/app.conf" App >/dev/null
echo 'later' | _as_user user1 tee "$home/app.conf" >/dev/null
_set_aside user1 "$home/app.conf" App >/dev/null
check "settings set aside, never over an earlier copy" "theirs later" "$(cat "$home/app.conf.bak") $(cat "$home"/app.conf.bak-*)"
check "nothing to set aside: nothing said" "" "$(_set_aside user1 "$home/app.conf" App)"

swizdb set app/key one
mv() { return 1; }
check_rc "a value that cannot be written" 1 swizdb set app/key two
unset -f mv
check "leaves the former one, and no draft" "one " "$(swizdb get app/key) $(find "$dbdir" -name '.set.*')"

echo "taken" | _write_user_file user1 "$home/conf"
check "a planted link to root's file is not followed" "root's root" "$(cat /root/secret) $(stat -c %U /root/secret)"
chmod 600 /root/secret
chmod 755 /root
rm_as_user user1 "$home/conf"
_as_user user1 ln -s /root/secret "$home/conf"
_rewrite_file user1 "$home/conf" cat
check "nor read for the user" "" "$(_as_user user1 cat "$home/conf" 2>/dev/null)"
_as_user user1 ln -s /root "$home/planted"
echo "x" | _write_user_file user1 "$home/planted/new" 2>/dev/null
check "a planted link to root's folder is not followed" "" "$(ls /root/new 2>/dev/null)"
rm_as_user user1 "$home/planted/secret" >/dev/null
check "nor to delete" "root's" "$(cat /root/secret)"
chmod 700 /root

exit "$fails"

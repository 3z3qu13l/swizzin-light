#!/bin/bash
# sources/functions/users: what nginx and Jellyfin may read in the home, given as its owner, and taken back
# shellcheck disable=SC2016 # nginx's variables, as text

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

# an account of its own: the other tests have the master's home as it was
useradd -m reader1
home=/home/reader1
id media >/dev/null 2>&1 || useradd --system -M media
# as <account> <file>: yes when it reads it
as() { if _test_as "$1" -r "$2"; then echo yes; else echo no; fi; }
me() { _as_user reader1 "$@"; }

chmod 750 "$home"
me mkdir -p "$home"/{torrents/rtorrent/sub,torrents/other,.config/app,library/films}
me sh -c 'cd ~reader1 && umask 077 && for f in torrents/rtorrent/sub/file torrents/other/file .config/app/key library/films/film; do echo x > "$f"; done'
me chmod 755 "$home/.config" "$home/.config/app"
me chmod 644 "$home/.config/app/key"
check_rc "nginx enters the home" 0 _home_acl reader1
check "an app's settings, readable by all, are open to it" yes "$(as www-data "$home/.config/app/key")"
_home_private reader1 >/dev/null
check "then closed" no "$(as www-data "$home/.config/app/key")"

me chmod 750 "$home/torrents"
check_rc "the downloads nginx lists" 0 _www_acl_served reader1 torrents/rtorrent
check "it reads them, not their neighbours" "yes no" "$(as www-data "$home/torrents/rtorrent/sub/file") $(as www-data "$home/torrents/other/file")"
me sh -c 'umask 077 && echo x > ~reader1/torrents/rtorrent/sub/later'
check "what comes later too" yes "$(as www-data "$home/torrents/rtorrent/sub/later")"
check "no other account" no "$(as user1 "$home/torrents/rtorrent/sub/file")"
echo secret >/root/planted
chmod 600 /root/planted
me ln -s /root/planted "$home/torrents/rtorrent/link"
_www_acl_served reader1 torrents/rtorrent >/dev/null
check "a planted link gives nothing of root's" "no 600" "$(as www-data /root/planted) $(stat -c %a /root/planted)"
check "a folder that is not there is skipped" "0 " "$(
    _www_acl_served reader1 torrents/none
    echo "$? "
)"

# two listings that go through ~/torrents
printf '  alias /home/$remote_user/torrents/qbittorrent;\n' >/etc/nginx/apps/qbtindex.conf
me mkdir -p "$home/torrents/qbittorrent"
_www_acl_served reader1 torrents/qbittorrent >/dev/null
_www_acl_drop reader1 torrents/rtorrent
check "taken back" no "$(as www-data "$home/torrents/rtorrent/sub/file")"
check "but the parent another listing needs" yes "$(as www-data "$home/torrents/qbittorrent")"
rm /etc/nginx/apps/qbtindex.conf
_www_acl_drop_all reader1
check "all of it, at the uninstall" "" "$(getfacl -cpR "$home/torrents" 2>/dev/null | grep www-data)"
check "nothing left on record" "" "$(swizdb get www-acl/reader1 2>/dev/null)"

check_rc "a library for the media server" 0 _media_acl media "$home/library"
check "it reads it, and nothing else in the home" "yes no no" "$(as media "$home/library/films/film") $(as media "$home/torrents/other/file") $(as media "$home")"
swizdb set media-access/media "$home/library"
_media_access_drop media
check "taken back before its account goes" "no 0" "$(as media "$home/library/films/film") $(getfacl -cpR "$home" 2>/dev/null | grep -c user:media)"
me ln -s /etc "$home/linked"
check_rc "a path that goes through a link" 1 _media_acl media "$home/linked"
check_rc "a folder of root's" 1 _media_acl media /etc

userdel -r reader1 2>/dev/null

exit "$fails"

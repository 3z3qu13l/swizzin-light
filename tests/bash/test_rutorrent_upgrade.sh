#!/bin/bash
# scripts/upgrade/rutorrent.sh: the new release, or the former one back, with what the server had changed in it; and the clone of
# the install
# shellcheck disable=SC2016,SC2329 # PHP, as text; the commands it stands in for are called by the scripts tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

r=/srv/rutorrent
# git reads the current folder, which may be hidden here
cd / || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com GIT_CONFIG_GLOBAL=/root/gitconfig
git config --global init.defaultBranch main
git config --global advice.detachedHead false
# release <tag>: a release of ruTorrent, each file with that tag in it but same.php
release() {
    mkdir -p /srv/up/{conf,plugins/{old,create}}
    echo same >/srv/up/conf/same.php
    for f in conf/other.php plugins/old/init.php index.html; do echo "$1" >"/srv/up/$f"; done
    printf '%s\n' "\$useExternal = false;" "\$limit = 5;" "// $1" >/srv/up/plugins/create/conf.php
    git -C /srv/up add -A && git -C /srv/up commit -qm "$1" && git -C /srv/up tag "$1"
}
git init -q /srv/up
release v5.3.1
release v5.3.2

# what the upgrade calls: GitHub's answer, the test of ruTorrent, whose result is in /root/works, and a tar that a full disk stops
curl() { echo https://github.com/Novik/ruTorrent/releases/tag/v5.3.2; }
systemctl() { :; }
bash() {
    case $1 in
    */tests/rutorrent.sh) grep -qx "$(cat /srv/rutorrent/index.html)" /root/works ;;
    */nginx/rutorrent.sh) ;;
    *) command bash "$@" ;;
    esac
}
tar() {
    command tar "$@"
    local rc=$?
    [[ -f /root/full && $* == *-xf* ]] || return "$rc"
    : >"$2/${*: -1}"
    return 1
}
export -f curl systemctl bash tar
# setup: v5.3.1, with two files of it changed and a plugin removed
setup() {
    rm -rf "$r" /root/full /root/rutorrent-*
    git clone -q --depth 1 -b v5.3.1 file:///srv/up "$r"
    echo mine | tee "$r/conf/same.php" >"$r/conf/other.php"
    rm -rf "$r/plugins/old"
    printf 'v5.3.1\nv5.3.2\n' >/root/works
}
upgrade() { command bash /etc/swizzin/scripts/upgrade/rutorrent.sh >/root/out 2>&1; }
# state: the release in place, the two files changed, the plugin removed, the copies kept
state() {
    echo "$(cat "$r/index.html") $(cat "$r/conf/same.php") $(cat "$r/conf/other.php") $([[ -e $r/plugins/old ]] && echo plugin)" \
        "$(for f in /root/rutorrent-*; do [[ ! -e $f ]] || command tar -xOf "$f" conf/same.php; done | paste -sd ' ')"
}

setup
check_rc "a new release" 0 upgrade
check "your file stays, but where the release has a new one: a copy of yours then" "v5.3.2 mine v5.3.2  mine" "$(state)"
check "root's only" "600" "$(stat -c %a /root/rutorrent-*)"
check "nothing left beside ruTorrent" "" "$(compgen -G '/srv/.swizzin-rutorrent.*')"
check_rc "the same one again" 0 upgrade
check "changes nothing" "v5.3.2 mine v5.3.2  mine" "$(state)"

setup
git -C "$r" checkout -q conf/other.php
check_rc "one that has no new version of your files" 0 upgrade
check "keeps no copy" "v5.3.2 mine v5.3.2  " "$(state)"

# plugins/create/conf.php, which the release changes too, once swizzin has set mktorrent in it
setup
git -C "$r" checkout -q conf/other.php
sed -i 's/useExternal = false;/useExternal = "mktorrent";/' "$r/plugins/create/conf.php"
check_rc "a plugin's settings that swizzin alone had changed" 0 upgrade
check "are set again, without a copy" '$useExternal = "mktorrent";  ' "$(head -n 1 "$r/plugins/create/conf.php") $(compgen -G '/root/rutorrent-*') "
setup
git -C "$r" checkout -q conf/other.php
sed -i -e 's/useExternal = false;/useExternal = "mktorrent";/' -e 's/limit = 5/limit = 99/' "$r/plugins/create/conf.php"
check_rc "those you changed too" 0 upgrade
check "are kept in the copy, which is named" "limit = 99 1" "$(command tar -xOf /root/rutorrent-*.tar plugins/create/conf.php | grep -o 'limit = 99') $(grep -c 'plugins/create/conf.php' /root/out)"
upgrade
check "again by the next upgrade" 1 "$(grep -c 'left copies' /root/out)"

setup
echo v5.3.1 >/root/works
check_rc "a release that fails its test" 1 upgrade
check "the former one is back, with all your files" "v5.3.1 mine mine  " "$(state)"

setup
: >/root/works
check_rc "a test that failed before too" 0 upgrade
check "is not the upgrade's fault" "v5.3.2 mine v5.3.2  mine" "$(state)"

setup
touch /root/full
check_rc "a disk that fills up while your files are put back" 1 upgrade
check "the release's are whole, and your copy is kept" "v5.3.2 same v5.3.2  mine" "$(state)"
check "the message names it" 1 "$(grep -c 'conf/same.php' /root/out)"

setup
touch /root/full
echo v5.3.1 >/root/works
check_rc "the same while the former release comes back" 1 upgrade
check "keeps your copy too" "v5.3.1 same v5.3.1  mine" "$(state)"
rm /root/full
echo later >"$r/conf/same.php"
printf 'v5.3.1\nv5.3.2\n' >/root/works
git -C "$r" checkout -q conf/other.php
upgrade
check "which the next upgrade does not write over" "mine" "$(command tar -xOf /root/rutorrent-v5.3.1-changed.tar conf/other.php)"

# rutorrent_install, up to the end of the clone
# shellcheck source=sources/functions/rutorrent
. /etc/swizzin/sources/functions/rutorrent
apt_install() { :; }
check_installed() { :; }
_rutorrent_take_back() { return 1; }
git() {
    [[ $1 == clone ]] || return
    mkdir -p "${*: -1}"/plugins/{dump,rss}
    [[ -z $cut ]] || return 1
}
rm -rf "$r"
cut=1
check_rc "a clone that is cut" 1 eval '(rutorrent_install)'
check "leaves nothing the next install would take for ruTorrent" "" "$(ls -d "$r" /srv/.swizzin-rutorrent.* 2>/dev/null)"
cut=
check_rc "the next one goes on" 1 eval '(rutorrent_install)'
check "with ruTorrent whole, readable by nginx, without the plugins swizzin leaves out" "rss 755" "$(ls "$r/plugins") $(stat -c %a "$r")"
mkdir /srv/.swizzin-rutorrent.killed
check "what a killed install left goes at the next one" 1 "$(_rutorrent_tmp >/dev/null && compgen -G '/srv/.swizzin-rutorrent.*' | wc -l)"
rm -rf "$r" /srv/up /srv/.swizzin-rutorrent.*

exit "$fails"

#!/bin/bash
# sources/functions/rtorrent and build: the port range of a new rTorrent, when there is something to build, which packages stay
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh
# shellcheck source=sources/functions/rtorrent
. /etc/swizzin/sources/functions/rtorrent

last=65420
# all is taken by a listener up to $last
ss() { seq 33000 "$last" | sed 's/^/LISTEN 0 128 0.0.0.0:/'; }
rtorrent_port_range
check "the only free block" "65421-65521" "$port-$portend"
last=65421
check_rc "fails when none is left" 1 rtorrent_port_range

installed=$rtorrent_version libraries="libtorrent.so => /usr/lib/libtorrent.so"
dpkg-query() { if [[ $* == *Status* ]]; then echo "installed $installed"; else echo "$installed"; fi; }
ldd() { echo "$libraries"; }
check_rc "that version runs: nothing to build" 0 rtorrent_current
RTORRENT_REBUILD=yes
check_rc "unless asked to" 1 rtorrent_current
RTORRENT_REBUILD=
touch "/root/libtorrent-rakshasa-$rtorrent_version.patch"
check_rc "or a patch of the admin's" 1 rtorrent_current
rm "/root/libtorrent-rakshasa-$rtorrent_version.patch"
libraries="libssl.so.3 => not found"
check_rc "or a library an upgrade of Debian took away" 1 rtorrent_current
installed=0.1
check_rc "or another version" 1 rtorrent_current

# an upgrade cut before its restart: the program of a running unit was replaced, or the unit is down
unit_wanted() { [[ -n $wanted ]]; }
systemctl() { if [[ $* == *is-active* ]]; then [[ -n $active ]]; else echo /../../../root/rtorrent-cgroup; fi; }
mkdir -p /root/rtorrent-cgroup
cp /usr/bin/sleep /root/program
/root/program 60 &
echo $! >/root/rtorrent-cgroup/cgroup.procs
until [[ $(readlink "/proc/$!/exe") == /root/program ]]; do sleep 0.1; done
wanted=1 active=1
check_rc "a unit that runs the installed program" 1 unit_stale app /root/program
cp /usr/bin/sleep /root/program.new && mv /root/program.new /root/program
check_rc "one that runs the former one" 0 unit_stale app /root/program
kill %1
active=
check_rc "one that is down" 0 unit_stale app /root/program
wanted=
check_rc "one the admin stopped" 1 unit_stale app /root/program

dpkg() { [[ -z $refused ]]; }
apt-mark() { :; }
mkdir -p /root/dist
touch /root/dist/{app_0.0,app_0.1,app_0.2,app-other_0.0}.deb
# kept: what is left of /root/dist
kept() { find /root/dist -name '*.deb' -printf '%f\n' | LC_ALL=C sort | paste -sd ' '; }
refused=1
check_rc "a package dpkg refuses" 1 eval '(install_deb app 0.2)'
check "deletes none" "app-other_0.0.deb app_0.0.deb app_0.1.deb app_0.2.deb" "$(kept)"
refused=
install_deb app 0.2 hold
check "the new one and the one it replaces stay, and those of others" "app-other_0.0.deb app_0.1.deb app_0.2.deb" "$(kept)"
installed=0.2
install_deb app 0.2
check "built again, the former one still" "app-other_0.0.deb app_0.1.deb app_0.2.deb" "$(kept)"

# a new version that does not stay up: the command that puts the former one back, on one line
rm -f /root/dist/*.deb
restart_checked() { [[ -n $stays ]]; }
touch /root/dist/{app,lib}_0.{9,10,11}.deb
back() { build_restart App app@me 0.11 app lib 2>&1; }
check "the former version, by number, both packages, held again" "dpkg -i /root/dist/app_0.10.deb /root/dist/lib_0.10.deb && apt-mark hold app && systemctl reset-failed app@me && systemctl restart app@me" "$(back | grep '^dpkg')"
check_rc "and a failure" 1 back
rm /root/dist/lib_0.10.deb
check "no command that would put one of them only" "" "$(back | grep '^dpkg')"
rm /root/dist/app_0.{9,10}.deb
check "nor without a former version" 1 "$(back | grep -c 'no former version')"
stays=1
check "one that stays up says nothing" "0 " "$(
    back
    echo "$? "
)"

exit "$fails"

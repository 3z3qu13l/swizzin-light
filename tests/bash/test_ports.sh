#!/bin/bash
# The ports swizzin gives: sources/functions/ports
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

used=" "
ss() {
    local p
    # a listing of every socket, or of one port
    if [[ $* == *sport* ]]; then
        p=${*: -1}
        [[ $used != *" ${p##*:} "* ]] || echo "LISTEN 0 1 127.0.0.1:${p##*:} *:*"
    else
        for p in $used; do echo "LISTEN 0 1 127.0.0.1:$p 0.0.0.0:*"; done
    fi
}

used=" 9091 9092 "
echo "server 127.0.0.1:9093;" >/etc/nginx/conf.d/other.conf
swizdb set ports/9094 other
check "the only free port of the range" 9095 "$(port 9091 9095)"
check "it is registered" test_ports "$(swizdb get ports/9095)"
check_rc "no free port left" 1 port 9091 9095

check "a kept port, still free" 9080 "$(port_again 9080 9080 9090 2>/dev/null)"
check "in use: another one" 9095 "$(swizdb clear ports/9095 && port_again 9091 9091 9095 2>/dev/null)"
check "given to another app: another one" 9095 "$(swizdb clear ports/9095 && port_again 9094 9091 9095 2>/dev/null)"
check "no port kept: a new one" 9095 "$(swizdb clear ports/9095 && port_again "" 9091 9095 2>/dev/null)"

# whose process listens, before the master's password goes there: the one ss names, whatever name it gave itself
sleep 300 &
other=$!
systemctl() { echo /system.slice/jellyfin.service; }
: >/root/cgroup
mount --bind /root/cgroup "/proc/$$/cgroup"
echo "0::/system.slice/jellyfin.service" >/root/cgroup
# has_port <users of the socket>: whether Jellyfin has the port
has_port() (
    users=$1
    ss() { echo "LISTEN 0 1 127.0.0.1:8920 0.0.0.0:* users:($users)"; }
    unit_has_port jellyfin 8920 && echo yes || echo no
)
check "the app has its port" yes "$(has_port "(\"jellyfin\",pid=$$,fd=3)")"
check "another process has it" no "$(has_port "(\"x\",pid=$other,fd=3)")"
check "another process, named as the app's" no "$(has_port "(\"x\",pid=$$,fd=3\",pid=$other,fd=3)")"
umount "/proc/$$/cgroup"
kill "$other"

port_release test_ports
check "an app removed gives its ports back, not another's" "9094" "$(command ls "$dbdir/ports" | paste -sd ' ')"
rm -f /etc/nginx/conf.d/other.conf

exit "$fails"

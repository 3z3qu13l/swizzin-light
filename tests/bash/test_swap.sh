#!/bin/bash
# sources/functions/tmp: the temporary swap of a build, on a system that takes it and on one that refuses it
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

if [[ -e /.swapfile ]]; then
    echo "not run: this machine has a /.swapfile of its own"
    exit 0
fi

# the memory and the disk of this machine do not count, and nothing is written there
awk() { [[ $* != *MemTotal*SwapTotal* ]] && command awk "$@"; }
df() { printf 'Filesystem\n/dev/x 0 0 %s 0%% /\n' "$room"; }
stat() { if [[ $3 == / ]]; then echo 1; else echo "$home"; fi; }
dd() { echo "dd" >>/root/swap && [[ $refuses != dd ]]; }
chmod() { [[ $* == *swapfile ]] || command chmod "$@"; }
mkswap() { [[ $refuses != mkswap ]]; }
swapon() { [[ $refuses != swapon ]]; }
# shellcheck disable=SC2032 # what a command runs by itself is not its concern
rm() { if [[ $* == *swapfile ]]; then echo "rm" >>/root/swap; else command rm "$@"; fi; }
# try <step the system refuses> <MB free> [<disk of the home>]: what is said, what was done, whether a swap is left to turn off
try() {
    refuses=$1 room=$2 home=${3:-1}
    : >/root/swap
    swap=
    check_swap_on >/root/said
    echo "$? $(grep -c 'Swap enabled' /root/said) $(grep -c 'No temporary swap' /root/said) $(paste -sd ' ' /root/swap) ${swap:-none}"
}
check "a swap that is taken" "0 1 0 dd true" "$(try "" 4096)"
for step in dd mkswap swapon; do
    check "refused by $step: said, taken away, and the build goes on" "0 0 1 dd rm none" "$(try "$step" 4096)"
done
check "no room for it and the build: said, and nothing is written" "0 0 1  none" "$(try "" 4095)"
touch /install/.rtorrent.lock
check "with rTorrent, what it keeps free too" "0 0 1  none 0 1 0 dd true" "$(try "" 9215) $(try "" 9216)"
check "but not when the home is on another disk" "0 1 0 dd true" "$(try "" 4096 2)"
rm -f /install/.rtorrent.lock

exit "$fails"

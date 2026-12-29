#!/bin/bash
# sources/functions/files: a config file is written whole, once, or not at all
# shellcheck disable=SC2329 # the command it stands in for is called by the function tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

f=/etc/swizzin-test/app.conf
written=()
check_rc "a new file, in a new folder" 0 write_if_changed "$f" "one"
write_if_changed "$f.other" "secret" 600
check "their content and mode" "one 644 600" "$(cat "$f") $(stat -c %a "$f" "$f.other" | paste -sd ' ')"
before=$(stat -c %i "$f")
write_if_changed "$f" "one"
check "the same content: not written again" "$before" "$(stat -c %i "$f")"
write_if_changed "$f" $'two\nlines'
check "each file written is named, that time only" "$f $f.other $f" "${written[*]}"
mv() { return 1; }
check_rc "one that cannot be written" 1 write_if_changed "$f" "three"
check "says so, out of what a config takes" "" "$(write_if_changed "$f" "three" 2>/dev/null)"
unset -f mv
check "leaves the former one, and no draft" "two lines 2" "$(paste -sd ' ' "$f") $(find "${f%/*}" -type f | wc -l)"
: >"$f"
write_if_changed "$f" ""
check "an empty one stays as it is" 0 "$(stat -c %s "$f")"
write_if_changed "$f.empty" ""
check "a missing one is made, empty content or not" 1 "$(find "$f.empty" | wc -l)"
rm -rf "${f%/*}"

check "the numbers of the accounts of people" "$(awk '/^UID_M(IN|AX)/ {print $2}' /etc/login.defs | sort -n | paste -sd ' ')" "$(_uid_limit UID_MIN) $(_uid_limit UID_MAX)"
cp -p /etc/login.defs /root/login.defs
sed -i '/^UID_M/d' /etc/login.defs
check "without them in login.defs" "1000 60000" "$(_uid_limit UID_MIN) $(_uid_limit UID_MAX)"
cp -p /root/login.defs /etc/login.defs

exit "$fails"

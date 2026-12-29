#!/bin/bash
# sources/functions/releases: a download is used only once checked, an upgrade starts only for a newer release
# shellcheck disable=SC2329 # the commands it stands in for are called by the functions tested

# shellcheck source=tests/bash/lib.sh
. /etc/swizzin/tests/bash/lib.sh

url=https://github.com/owner/app/releases/download/v2/app.tar.gz
file=/root/app.tar.gz
sum=$(echo release | sha256sum | cut -d' ' -f1)
other=$(echo other | sha256sum | cut -d' ' -f1)
reachable=1
# the release at its URL, and GitHub's answer on it
curl() {
    local out='' url=${*: -1}
    while (($#)); do
        [[ $1 != -o ]] || out=$2
        shift
    done
    [[ -n $reachable ]] || return 22
    case $url in
    *api.github.com*) echo "{\"assets\": [{\"name\": \"$asset\", \"digest\": \"sha256:$given\"}]}" ;;
    *) echo release >"$out" ;;
    esac
}
# fetch <check>: the exit code, then whether the file is there
fetch() {
    rm -f "$file"
    (release_fetch App "$url" "$file" "$1") >/dev/null 2>&1
    echo "$? $([[ -f $file ]] && echo file)"
}

asset=app.tar.gz given=$sum
check "the sha256 GitHub gives" "0 file" "$(fetch digest)"
check "the right sha256" "0 file" "$(fetch "$sum")"
check "another sha256" "1 " "$(fetch "$other")"
check "no sha256 known for this version" "1 " "$(fetch "")"
given=$other
check "GitHub gives another one" "1 " "$(fetch digest)"
asset=other.tar.gz given=$sum
check "none for this file" "1 " "$(fetch digest)"
check "what is no sha256" "1 " "$(fetch sums.txt)"
reachable=
check "no answer" "1 " "$(fetch "$sum")"

rm -rf /opt/app /opt/app.*
mkdir /opt/app
check "no version known" "" "$(release_installed_version /opt/app)"
echo '{"name": "app", "version": "1.2"}' >/opt/app/package.json
check "the version of a Node.js app" 1.2 "$(release_installed_version /opt/app)"
echo 1.4 >/opt/app/.swizzin-version
check "of the file swizzin writes" 1.4 "$(release_installed_version /opt/app)"

on_github=v1.4
github_latest_version() { [[ -n $on_github ]] && echo "$on_github"; }
app_download_latest() {
    echo ran >/root/ran
    echo 1.5 >/opt/app/.swizzin-version
}
rm -f /root/ran
upgrade_release app App owner/app /opt/app >/dev/null
check "already the latest" "" "$(cat /root/ran 2>/dev/null)"
on_github=v1.5
upgrade_release app App owner/app /opt/app >/dev/null
check "a newer one" ran "$(cat /root/ran 2>/dev/null)"
# an earlier upgrade did not start
rm /root/ran
mkdir /opt/app.old
upgrade_release app App owner/app /opt/app >/dev/null
check "the same one again when the last upgrade did not start" ran "$(cat /root/ran 2>/dev/null)"
check "its version on stdout" v1.5 "$(github_latest_or_exit App owner/app 2>/dev/null)"
on_github=
check "nothing on stdout without an answer" "1 " "$(
    out=$(github_latest_or_exit App owner/app 2>/dev/null)
    echo "$? $out"
)"

exit "$fails"

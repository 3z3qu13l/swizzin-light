#!/bin/bash
# ruTorrent upgrader: the latest release of the same major version, from ruTorrent's own git clone, then its
# nginx config brought up to date
# no-rollback: _rutorrent_go_back checks out the commit ruTorrent was on when the new release fails its test

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/rutorrent
. /etc/swizzin/sources/functions/rutorrent

# What the server changed in the release is kept across the checkout: the plugins removed (by the install or
# box rtx) stay removed, and each tracked file it changed (an admin's settings, swizzin's) is put back from
# $saved, unless release $1 changed that file too: the release's is kept and the server's copy stays in
# $saved, but when only swizzin had changed it: its plugin settings are always written again. Then the new files
# become root's like the rest of the code. Without $1 (going back), everything is put back. Sets kept_copy when
# $saved has a file ruTorrent has not
function _rutorrent_after_checkout() {
    local new=$1 p f tmp replaced=() lost=()
    kept_copy=
    tmp=$(_rutorrent_tmp)
    for p in "${removed[@]}"; do rm -rf "/srv/rutorrent/$p"; done
    for f in "${changed[@]}"; do
        if [[ -n $new ]] && ! rutorrent_git diff --quiet "$previous" "refs/tags/$new" -- "$f" 2>> "$log"; then
            # the former release's, with what swizzin sets in it
            [[ -n $tmp ]] && mkdir -p "$tmp/former/${f%/*}" && rutorrent_git show "$previous:$f" > "$tmp/former/$f" 2>> "$log" &&
                rutorrent_plugin_confs "$tmp/former" && tar -xOf "$saved" -- "$f" 2>> "$log" | cmp -s - "$tmp/former/$f" || replaced+=("$f")
            continue
        fi
        # beside, then renamed: on a full disk the release's file stays, whole
        [[ -n $tmp ]] && tar -C "$tmp" -xf "$saved" -- "$f" 2>> "$log" && mv -fT "$tmp/$f" "/srv/rutorrent/$f" 2>> "$log" || lost+=("$f")
    done
    rm -rf "$tmp"
    rutorrent_plugin_confs
    rutorrent_perms
    if ((${#replaced[@]})); then
        echo_warn "ruTorrent ${new} has a new version of these files you changed, which replaced yours: ${replaced[*]}. Your copies are in $saved"
        kept_copy=1
    fi
    if ((${#lost[@]})); then
        echo_error "Could not put back these files you changed in ruTorrent (full disk? see $log): ${lost[*]}. ruTorrent has its release's, your copies are in $saved"
        kept_copy=1
        rc=1
    fi
}

# Back to the commit ruTorrent was on, with everything the server had changed in it
function _rutorrent_go_back() {
    # a stop in between would leave it between two versions
    trap '' INT HUP TERM
    if rutorrent_git -c core.fsmonitor= checkout -q -f "$previous" >> "$log" 2>&1; then
        _rutorrent_after_checkout
        if [[ -z $kept_copy ]]; then
            rm -f "$saved"
            echo_info "ruTorrent is back on its former release, with the files you changed"
        fi
    else
        echo_error "ruTorrent is between two versions (see $log): reinstall it. The files you changed are in $saved"
    fi
    trap - INT HUP TERM
}

# Moves ruTorrent's clone to tag $1, or back to the commit it was on if that fails
function _rutorrent_upgrade_to() {
    local tag=$1 p
    previous=$(rutorrent_git rev-parse HEAD) || return 1
    removed=()
    while IFS= read -r p; do
        [[ -d /srv/rutorrent/$p ]] || removed+=("$p")
    done < <(rutorrent_git ls-tree -d --name-only HEAD plugins/)
    readarray -t changed < <(rutorrent_git diff --name-only --diff-filter=MT HEAD -- . ':!share')
    # root's only: an admin's settings can hold logins
    saved=/root/rutorrent-$(rutorrent_git describe --tags --abbrev=0)-changed.tar
    # never over the copy an earlier upgrade left: it may be the only one
    [[ ! -e $saved ]] || saved=${saved%.tar}-$(date +%Y%m%d-%H%M%S).tar
    # until ruTorrent changes, the copy is of no use
    tmp_cleanup_add "$saved"
    # from a list: tar refuses an empty archive given no names
    if ! (umask 077 && printf '%s\n' "${changed[@]}" | grep . | tar -C /srv/rutorrent -cf "$saved" --verbatim-files-from -T -) >> "$log" 2>&1; then
        echo_warn "Could not save the files changed in ruTorrent, it stays as it is"
        return 1
    fi

    echo_progress_start "Upgrading ruTorrent to ${tag}"
    if ! rutorrent_git -c core.fsmonitor= fetch -q --depth 1 origin "refs/tags/${tag}:refs/tags/${tag}" >> "$log" 2>&1; then
        echo_warn "Could not download ruTorrent ${tag}, it stays as it is"
        return 1
    fi
    # a stop in between would leave the release's settings and its removed plugins back
    trap '' INT HUP TERM
    tmp_cleanup_keep "$saved"
    if ! rutorrent_git -c core.fsmonitor= checkout -q -f "refs/tags/${tag}" >> "$log" 2>&1; then
        echo_warn "Could not switch ruTorrent to ${tag} (see $log), it goes back to the release it had"
        _rutorrent_go_back
        return 1
    fi
    _rutorrent_after_checkout "$tag"
    trap - INT HUP TERM
    echo_progress_done "ruTorrent ${tag} installed"
}

copies=(/root/rutorrent-*-changed*.tar)
[[ ! -e ${copies[0]} ]] ||
    echo_info "An earlier upgrade of ruTorrent left copies of files you changed: ${copies[*]}. Delete them once you have what you need"
rc=0
current=$(rutorrent_git describe --tags --abbrev=0 2> /dev/null)
latest=$(github_latest_version Novik/ruTorrent)
if [[ -z $current ]]; then
    echo_warn "ruTorrent's version could not be read: run box update, then box upgrade rutorrent again"
    rc=1
elif [[ ! $latest =~ ^v?[0-9][0-9A-Za-z.+-]*$ ]]; then
    echo_warn "Could not find the latest ruTorrent release, it stays at ${current}"
    rc=1
elif dpkg --compare-versions "${latest#v}" le "${current#v}"; then
    echo_info "ruTorrent ${current} is up to date"
elif current_major=${current#v} latest_major=${latest#v} && [[ ${current_major%%.*} != "${latest_major%%.*}" ]]; then
    echo_warn "ruTorrent ${latest} is a new major version: its plugins may not work with ${current}'s. Reinstall ruTorrent to get it"
else
    # an rTorrent stopped or broken before is not this upgrade's failure
    bash /etc/swizzin/scripts/tests/rutorrent.sh >> "$log" 2>&1 && worked=1
    if _rutorrent_upgrade_to "$latest"; then upgraded=1; else rc=1; fi
fi

bash /etc/swizzin/scripts/nginx/rutorrent.sh || rc=1
systemctl reload nginx
# its opcache would keep serving the old release's files, mixed with the new ones, for minutes
rutorrent_php_restart
if [[ -n $upgraded && -n $worked ]] && ! bash /etc/swizzin/scripts/tests/rutorrent.sh; then
    echo_error "ruTorrent ${latest} fails its test (above), which ${current} passed: going back to it"
    _rutorrent_go_back
    rutorrent_php_restart
    rc=1
elif [[ -n $upgraded ]]; then
    [[ -n $worked ]] || echo_warn "ruTorrent ${latest} is not checked: its test failed before the upgrade too, as when rTorrent is stopped. Once it runs: box test rutorrent"
    [[ -n $kept_copy ]] || rm -f "$saved"
fi
((rc == 0)) && echo_success "ruTorrent and its nginx config are up to date"
exit "$rc"

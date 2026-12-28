#!/bin/bash
# swizdash upgrade, installs the release pinned in sources/functions/swizdash

#shellcheck source=sources/functions/swizdash
. /etc/swizzin/sources/functions/swizdash
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils

function _swizdash_nginx() {
    bash /etc/swizzin/scripts/nginx/swizdash.sh && systemctl reload nginx
}

if [[ -z $SWIZDASH_ARCHIVE && $(release_installed_version "$swizdash_dir") == "$swizdash_version" ]]; then
    # written again all the same: an earlier upgrade may have stopped before it
    _swizdash_nginx || echo_warn "Could not write swizdash's nginx config: run box upgrade swizdash again once nginx -t passes"
    echo_info "swizdash is already at ${swizdash_version}, the version swizzin pins: box update brings newer pins"
    exit 0
fi

swizdash_download
swizdash_token
# nginx only once the new release answered: a release put back keeps the config written for it
if ! _swizdash_nginx; then
    echo_error "swizdash's nginx config could not be written: run box upgrade swizdash again once nginx -t passes"
    exit 1
fi
swizdash_systemd
echo_success "swizdash upgraded"

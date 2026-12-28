#!/bin/bash
# ruTorrent installation wrapper

if [[ ! -f /install/.rtorrent.lock ]]; then
    echo_error "ruTorrent is a GUI for rTorrent, which doesn't appear to be installed. Exiting."
    exit 1
fi

# before the nginx script, which writes ruTorrent's lock
if [[ ! -f /install/.ffmpeg.lock ]]; then
    bash /etc/swizzin/scripts/install/ffmpeg.sh || exit 1
fi

bash /etc/swizzin/scripts/nginx/rutorrent.sh || {
    echo_error "Something went wrong"
    exit 1
}
systemctl reload nginx

echo_success "ruTorrent installed"

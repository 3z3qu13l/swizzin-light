#!/bin/bash
# ffmpeg remover, only while no app needs it. box runs it only with /install/.ffmpeg.lock:
# without it, the ffmpeg may be the admin's own (apt_install marks it as manually installed)
if [[ -f /install/.rutorrent.lock ]]; then
    echo_error "ffmpeg stays, ruTorrent needs it"
    exit 1
fi
# apt would remove every package that depends on ffmpeg with it
others=$(apt_dependants ffmpeg)
if [[ -n $others ]]; then
    echo_error "ffmpeg stays, removing it would also remove: ${others//$'\n'/ }"
    exit 1
fi
apt_remove ffmpeg
rm -f /install/.ffmpeg.lock

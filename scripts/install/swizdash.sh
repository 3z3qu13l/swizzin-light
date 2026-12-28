#!/bin/bash
# swizdash installer
# https://github.com/3z3qu13l/swizzin-dashboard
#
# GNU General Public License v3.0 or later

#shellcheck source=sources/functions/swizdash
. /etc/swizzin/sources/functions/swizdash
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx

if ! id swizdash > /dev/null 2>&1; then
    useradd --system --home-dir /var/lib/swizdash --no-create-home --shell /usr/sbin/nologin swizdash
fi
# a usage history kept while its account was deleted by hand: its uid may be another account's now.
# Root's first, so no link planted in it is followed, then the account's, before the release swap copies it as swizdash
if [[ -d /var/lib/swizdash && $(stat -c %U /var/lib/swizdash) != swizdash ]]; then
    if ! root_own_tree /var/lib/swizdash || ! chmod 700 /var/lib/swizdash ||
        ! find /var/lib/swizdash -execdir chown -h swizdash:swizdash {} +; then
        echo_error "Could not give the kept /var/lib/swizdash to the swizdash account (see $log)"
        exit 1
    fi
fi
# box writes the install and removal logs here, the dashboard only reads them
mkdir -p /var/log/swizdash/jobs
chown root:swizdash /var/log/swizdash /var/log/swizdash/jobs
chmod 0750 /var/log/swizdash /var/log/swizdash/jobs

# left by an install that failed, they would be started before their settings are written
systemctl stop swizdash.socket swizdash >> "$log" 2>&1
systemctl reset-failed swizdash.socket swizdash >> "$log" 2>&1
swizdash_download

echo_progress_start "Configuring swizdash"
swizdash_token
systemctl enable -q swizdash.socket swizdash >> "$log" 2>&1
systemctl restart swizdash.socket
echo_progress_done

nginx_app_setup swizdash swizdash
app_must_start swizdash swizdash _swizdash_answers

touch /install/.swizdash.lock
echo_success "swizdash installed"
echo_info "swizdash is available at https://<your server>:$(nginx_conf_port /etc/nginx/sites-enabled/swizdash), log in with your swizzin password"

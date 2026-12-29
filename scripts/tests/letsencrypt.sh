#!/usr/bin/env bash
# Let's Encrypt tests, which box test runs once there is a certificate, as it has no lock. Each certificate box install
# letsencrypt put in /etc/nginx/ssl is there, valid 14 more days at least and renewed by acme.sh, and the main site serves the one its
# nginx config names. One of the admin's own there only has to be valid

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/letsencrypt
. /etc/swizzin/sources/functions/letsencrypt

main=$(nginx_main_setting ssl_certificate)
[[ $main == /etc/nginx/ssl/*/fullchain.pem ]] || main=
mapfile -t hosts < <(le_hosts)
if [[ -z $main ]] && ((${#hosts[@]} == 0)); then
    echo_warn "Let's Encrypt is not set up, nothing to check: no certificate in /etc/nginx/ssl (box install letsencrypt)"
    exit 0
fi

renewed=
for host in "${hosts[@]}"; do
    cert=/etc/nginx/ssl/$host/fullchain.pem
    # what the admin runs when nothing uses that name any more
    drop="rm -r '/etc/nginx/ssl/$host'"
    if conf=$(le_conf "$host"); then
        renewed=1
        option=
        [[ $conf != *_ecc/* ]] || option=" --ecc"
        drop="/root/.acme.sh/acme.sh --remove -d '$host'$option; $drop"
    fi
    echo_log_only "Checking the certificate of $host"
    if ! le_cert_ready "$host"; then
        echo_warn "The certificate or key of $host in /etc/nginx/ssl/$host is empty or missing"
        BAD=true
    elif le_cert_ending "$host"; then
        echo_warn "The certificate of $host expires in less than 14 days ($(openssl x509 -enddate -noout -in "$cert" 2> /dev/null)): acme.sh has not renewed it, see /root/.acme.sh/acme.sh --cron --home /root/.acme.sh. If nothing uses that name any more: $drop"
        BAD=true
    fi
    if [[ -z $conf ]]; then
        echo_warn "acme.sh does not renew the certificate of $host (no /root/.acme.sh/$host/$host.conf): that is up to you"
    elif grep -qF "Le_Webroot='${le_webroot}'" "$conf" && ! le_webroot_answers "$host"; then
        echo_warn "The certificate of $host cannot be renewed: nginx does not serve $le_webroot at http://$host/.well-known/acme-challenge/. Run box install letsencrypt for $host again"
        BAD=true
    fi
done

if [[ -n $renewed ]] && ! crontab -l 2> /dev/null | grep -q 'acme\.sh --cron' && [[ -z $(systemctl list-timers --all --no-legend 'acme*' 2> /dev/null) ]]; then
    echo_warn "No cron job or timer runs acme.sh --cron: no certificate is renewed (/root/.acme.sh/acme.sh --install-cronjob)"
    BAD=true
fi

# the certificate nginx sends on port 443 is the file its config names: nginx reloaded after each renewal
if [[ -n $main ]]; then
    host=${main%/fullchain.pem}
    host=${host##*/}
    echo_log_only "Checking that the main site serves $main"
    file=$(openssl x509 -noout -fingerprint -sha256 -in "$main" 2> /dev/null)
    served=$(timeout 15 openssl s_client -connect 127.0.0.1:443 -servername "$host" < /dev/null 2> /dev/null | openssl x509 -noout -fingerprint -sha256 2> /dev/null)
    if [[ -z $file ]]; then
        echo_warn "The main site's nginx config names $main, which is missing or not a certificate"
        BAD=true
    elif [[ $served != "$file" ]]; then
        echo_warn "nginx does not serve $main on port 443: systemctl reload nginx"
        BAD=true
    fi
fi

evaluate_bad "letsencrypt"

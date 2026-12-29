#!/bin/bash
# swizdash gets its own HTTPS port with the swizzin login

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx

listen_port=$(nginx_conf_port /etc/nginx/sites-enabled/swizdash)
# 8444 the first time, when free; then the port it had before box remove, whose data was kept
if [[ -z $listen_port ]] && ! swizdb get swizdash/nginx-port > /dev/null 2>&1 && ! ss -Htln "sport = :8444" | grep -q .; then
    listen_port=8444
fi
listen_port=$(nginx_own_port swizdash "$listen_port")

# written again from swizdash's own token when it is missing, but for nginx_confs_stale
if [[ ! -s /etc/nginx/swizdash-token.conf && -z $SWIZZIN_NGINX_CHECK ]]; then
    #shellcheck source=sources/functions/swizdash
    . /etc/swizzin/sources/functions/swizdash
    swizdash_token
fi
# a broken server block would take the whole nginx down; without the password file, nobody logs in
if [[ ! -s /etc/nginx/swizdash-token.conf || ! -s /etc/htpasswd ]] || ! head=$(nginx_ssl_server_head "$listen_port"); then
    echo_error "Could not find the nginx certificate, the swizdash token or the password file, swizdash nginx config not written"
    exit 1
fi

nginx_app_conf /etc/nginx/sites-enabled/swizdash "swizdash" << NGINX || exit 1
# requests per visitor (nginx_login_zone; sites-enabled is read in the http block)
limit_req_zone \$swizzin_visitor zone=swizdash:2m rate=5r/s;

server {
${head}

  auth_basic "What's the password?";
  auth_basic_user_file /etc/htpasswd;
  # Slows down password guessing. It counts every request: an open page polls about 1 a second and loads some 20
  # files at once (hidden tabs do not poll), one or two open windows stay far below. Counting only refused logins
  # (error_page 401) would not stop guessing: nginx checks the password first, a right guess would still get through.
  limit_req zone=swizdash burst=100 nodelay;
  limit_req_status 429;

  location / {
    proxy_pass http://unix:/run/swizdash/http.sock;
    proxy_http_version 1.1;
    proxy_set_header Host \$http_host;
    proxy_set_header Authorization "";
    # who logged in, replacing any header of that name the browser sent: swizdash trusts it with the token below
    proxy_set_header X-Swizdash-User \$remote_user;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-For \$remote_addr;
    proxy_set_header X-Forwarded-Proto \$scheme;
    include /etc/nginx/swizdash-token.conf;
    proxy_read_timeout 180s;
  }
}
NGINX

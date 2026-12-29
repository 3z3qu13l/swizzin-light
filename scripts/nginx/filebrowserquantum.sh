#!/bin/bash
# FileBrowser Quantum behind nginx, under /filebrowserquantum/

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx
#shellcheck source=sources/functions/filebrowserquantum
. /etc/swizzin/sources/functions/filebrowserquantum

config=$(_fbq_config)
if ! port=$(yaml_port "$config") || _port_elsewhere filebrowserquantum "$port"; then
    echo_error "No valid port in $config, or another app's: FileBrowser Quantum's nginx config is not written"
    exit 1
fi

nginx_app_conf /etc/nginx/apps/filebrowserquantum.conf "FileBrowser Quantum" <<- NGX || exit 1
	location /filebrowserquantum/ {
	    proxy_pass http://127.0.0.1:${port};
	    include /etc/nginx/snippets/proxy-app.conf;
	    # its own tokens, not the site password (nginx_login_zone)
	    proxy_set_header Authorization \$swizzin_authorization;
	    auth_basic off;
	    $(nginx_error_quiet)

	    # WebDAV, its files as a network drive: another way in, which swizzin leaves closed
	    location /filebrowserquantum/dav/ {
	        return 404;
	    }

	    # setting up the second factor takes the password, without the limits of its login
	    location ~* ^/filebrowserquantum/api/auth/otp/generate {
	        $(nginx_login_limit)
	        proxy_pass http://127.0.0.1:${port};
	    }
	}
NGX

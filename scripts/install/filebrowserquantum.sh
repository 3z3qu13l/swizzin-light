#!/bin/bash
# FileBrowser Quantum installer

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/units
. /etc/swizzin/sources/functions/units
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx
#shellcheck source=sources/functions/filebrowserquantum
. /etc/swizzin/sources/functions/filebrowserquantum

user=$(_get_master_username)
confdir="/home/${user}/.config/filebrowserquantum"
# left running by an install that failed, it would hold its own port
systemctl stop filebrowserquantum >> "$log" 2>&1
# the port of the settings box remove kept, if any
port=$(port_again "$(yaml_port "$confdir/config.yaml")" 10001 32001)

filebrowserquantum_download_latest

echo_progress_start "Configuring FileBrowser Quantum"
_as_user "$user" mkdir -p -m 700 "$confdir" || {
    echo_error "Could not create $confdir"
    exit 1
}
# kept settings may have turned its login off, the only one in front of the whole home
if _as_user "$user" test -s "$confdir/config.yaml"; then
    _rewrite_file "$user" "$confdir/config.yaml" sed '/^ \+noauth: *true/d'
fi
_keep_user_conf "$user" "$confdir/config.yaml" port listen baseURL <<- YAML || exit 1
	http:
	  port: ${port}
	  listen: 127.0.0.1
	  baseURL: /filebrowserquantum/
	  # the forwarded headers are trusted from nginx only
	  trustProxyHeaders: true
	  trustedProxies:
	    - 127.0.0.1
	server:
	  sources:
	    - path: /home/${user}
	      name: Home
	      config:
	        rules:
	          # not indexed nor searched, still open to browse
	          - folderPath: /.cache
	            viewable: true
	          # closed to it by unit_hide_keys: not shown, and no error at each scan
	          - folderPath: /.ssh
	          - folderPath: /.gnupg
	  database:
	    path: ${confdir}/filebrowser.sqlite
	  cacheDir: ${confdir}/cache
	auth:
	  methods:
	    password:
	      enabled: true
	      adminUsername: ${user}
	      # swizzin checks the password strength already
	      minLength: 1
YAML
_as_user "$user" chmod 700 "$confdir"

if ! fbq_set_password "$user" "$(_get_user_password "$user")"; then
    echo_warn "Could not create the FileBrowser Quantum user (see $log), run box chpasswd ${user} to retry"
fi

unit_write filebrowserquantum "$user" "FileBrowser Quantum, web file manager" "${fbq_bin} -c ${confdir}/config.yaml" \
    UMask=002 "WorkingDirectory=${confdir}" TimeoutStopSec=20
echo_progress_done

nginx_app_setup filebrowserquantum "FileBrowser Quantum"

systemctl enable -q --now filebrowserquantum >> "$log" 2>&1
app_must_start "FileBrowser Quantum" filebrowserquantum _fbq_answers
touch /install/.filebrowserquantum.lock

echo_success "FileBrowser Quantum installed, on /filebrowserquantum/"
echo_info "Log in with your swizzin credentials. The first start takes about a minute"

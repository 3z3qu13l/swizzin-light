#!/usr/bin/env bash
#
# authors: liara userdocs flying-sausages
#
# Licensed under GNU General Public License v3.0 GPL-3 (in short)
#
#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/nginx
. /etc/swizzin/sources/functions/nginx
#shellcheck source=sources/functions/jellyfin
. /etc/swizzin/sources/functions/jellyfin

# Create the required directories for this application.
mkdir -p /etc/jellyfin
# jellyfin once it was installed: what goes there is written as it, as root would follow a link planted there
owner=$(stat -c %U /etc/jellyfin)
#
# A self-signed certificate of its own, in the format .NET reads
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj /CN=jellyfin -keyout /dev/stdout -out /dev/stdout 2>> "$log" |
    openssl pkcs12 -export -passout pass: 2>> "$log" |
    _write_user_file "$owner" "$jellyfin_pfx"
if ! _as_user "$owner" test -s "$jellyfin_pfx"; then
    echo_error "Could not write Jellyfin's certificate, ${jellyfin_pfx} (see $log)"
    exit 1
fi
#
# Create the network.xml. This is the applications network configuration file. A kept one stays, but for the settings
# below: the ports Jellyfin listens on and the address nginx/jellyfin.sh sets go back to these
_keep_user_conf "$owner" "$jellyfin_xml" RequireHttps CertificatePath CertificatePassword \
    BaseUrl PublicHttpsPort EnableHttps EnableUPnP EnableRemoteAccess InternalHttpPort InternalHttpsPort \
    LocalNetworkAddresses <<- CONFIG || exit 1
<?xml version="1.0" encoding="utf-8"?>
<NetworkConfiguration xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
  <RequireHttps>true</RequireHttps>
  <CertificatePath>${jellyfin_pfx}</CertificatePath>
  <CertificatePassword />
  <BaseUrl />
  <PublicHttpsPort>8920</PublicHttpsPort>
  <InternalHttpPort>8096</InternalHttpPort>
  <InternalHttpsPort>8920</InternalHttpsPort>
  <EnableHttps>true</EnableHttps>
  <PublicHttpPort>8096</PublicHttpPort>
  <EnableIPv6>false</EnableIPv6>
  <EnableIPv4>true</EnableIPv4>
  <IgnoreVirtualInterfaces>true</IgnoreVirtualInterfaces>
  <PublishedServerUriBySubnet />
  <RemoteIPFilter />
  <IsRemoteIPFilterBlacklist>false</IsRemoteIPFilterBlacklist>
  <EnableUPnP>false</EnableUPnP>
  <EnableRemoteAccess>true</EnableRemoteAccess>
  <LocalNetworkSubnets />
  <LocalNetworkAddresses>
    <string>127.0.0.1</string>
  </LocalNetworkAddresses>
  <KnownProxies />
</NetworkConfiguration>
CONFIG

#
# Add the jellyfin official repository and key to our installation so we can use apt-get to install jellyfin.
apt_repo_add jellyfin Jellyfin "https://repo.jellyfin.org/debian/jellyfin_team.gpg.key" /usr/share/keyrings/jellyfin-archive-keyring.gpg \
    /etc/apt/sources.list.d/jellyfin.list "https://repo.jellyfin.org/debian $(_os_codename) main" 'jellyfin*' || exit 1
#
# install jellyfin (it pulls its own jellyfin-ffmpeg) using apt functions.
# before its first start: an admin found later, unless swizdb already says so, comes from an earlier install
jellyfin_kept || swizdb set jellyfin/new yes
# its wizard answers no other machine or local account until the master is its admin
firststart_offline jellyfin 8096 8920
# not started by the package: it could not read its certificate, root's until the package made the jellyfin account
apt_install_masked jellyfin -- jellyfin

chown -h jellyfin:jellyfin "$jellyfin_xml" "$jellyfin_pfx"
# its settings are its own: the other accounts read none of them
chown jellyfin:adm /etc/jellyfin
chmod 750 /etc/jellyfin
systemctl enable -q jellyfin >> "$log" 2>&1
# not start: left running by an install that did not finish, it would keep its former settings
systemctl restart jellyfin
jellyfin_finish_wizard || install_no_login jellyfin Jellyfin
# after the wizard: /jellyfin has no site password. Before the drop-in goes: Jellyfin stays closed to the network when its
# address cannot be set. Stopped first, once: a restart right after a start waits for its stop timeout, then kills it
systemctl stop jellyfin
nginx_app_setup jellyfin Jellyfin
firststart_online jellyfin
systemctl start jellyfin
app_must_start Jellyfin jellyfin wait_http "$(_jellyfin_api)/System/Info/Public" 300 -fk
#
# This file is created after installation to prevent reinstalling. You will need to remove the app first which deletes this file.
touch /install/.jellyfin.lock
#
echo_success "Jellyfin installed"
echo_info "Jellyfin reads none of your folders yet. For each library folder, run: box media-access jellyfin <folder>"

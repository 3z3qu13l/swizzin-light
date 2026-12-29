#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/filebrowserquantum
. /etc/swizzin/sources/functions/filebrowserquantum

check_service "filebrowserquantum" || BAD=true
# its own login is the only one, nginx asks none. Its API, at its baseURL
if url=$(fbq_url); then
    check_login_asked "FileBrowser Quantum" "${url}api/resources" || BAD=true
    # its login is open to the Internet
    fbq_opens_with_master
    case $? in
        1) ;;
        0)
            echo_warn "FileBrowser Quantum opens with your password, which also opens SSH and sudo: run box update"
            BAD=true
            ;;
        3)
            echo_warn "FileBrowser Quantum opens with your password, which also opens SSH and sudo: give it another one in its settings"
            BAD=true
            ;;
        *)
            echo_warn "FileBrowser Quantum gave no clear answer to a login (see $log), so whether your password opens it is not known: try again in 15 minutes"
            BAD=true
            ;;
    esac
else
    echo_warn "No valid FileBrowser Quantum port in $(_fbq_config)"
    BAD=true
fi
check_nginx --open "filebrowserquantum" || BAD=true

check_login_limit "FileBrowser Quantum" filebrowserquantum/api/auth/{login,otp/generate,password/change-required} || BAD=true

port=$(grep -oP ':\K[0-9]+(?=/)' <<< "$url")
[[ -z $port ]] || check_local_guard "FileBrowser Quantum" "$port" || BAD=true

evaluate_bad "filebrowserquantum"

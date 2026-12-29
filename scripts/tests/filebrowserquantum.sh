#!/usr/bin/env bash

#shellcheck source=sources/functions/tests
. /etc/swizzin/sources/functions/tests
#shellcheck source=sources/functions/filebrowserquantum
. /etc/swizzin/sources/functions/filebrowserquantum

# fbq_login <url> <user>: 0 when FileBrowser Quantum takes the user's swizzin login, 1 when it refuses it (401), 2 for any other
# answer
fbq_login() {
    local answer
    # shellcheck disable=SC2016 # the $ is jq's
    answer=$(login_body "$2" '"header = \"X-Password: \(. | @uri)\""' |
        curl -s --connect-timeout 10 --max-time 30 -K - -X POST -w '\n%{http_code}' "${1}api/auth/login?username=$2")
    case $answer in
        *$'\n'200) return 0 ;;
        # asked once the password is right
        *"OTP code is required"*$'\n'403) return 0 ;;
        *$'\n'401) return 1 ;;
        *) ;;
    esac
    echo_log_only "$1 answered ${answer##*$'\n'} to a login"
    return 2
}

check_service "filebrowserquantum" || BAD=true
# its own login is the only one, nginx asks none. Its API, at its baseURL
if url=$(fbq_url); then
    check_login_asked "FileBrowser Quantum" "${url}api/resources" || BAD=true
    check_own_login "FileBrowser Quantum" fbq_login "$url" "$(_get_master_username)" || BAD=true
else
    echo_warn "No valid FileBrowser Quantum port in $(_fbq_config)"
    BAD=true
fi
check_nginx --open "filebrowserquantum" || BAD=true

check_login_limit "FileBrowser Quantum" filebrowserquantum/api/auth/{login,otp/generate,password/change-required} || BAD=true

port=$(grep -oP ':\K[0-9]+(?=/)' <<< "$url")
[[ -z $port ]] || check_local_guard "FileBrowser Quantum" "$port" || BAD=true

evaluate_bad "filebrowserquantum"

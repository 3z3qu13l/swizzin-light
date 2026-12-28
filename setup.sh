#!/bin/bash
#################################################################################
# Installation script for swizzin
# Many credits to QuickBox for the package repo
#
# Package installers copyright QuickBox.io (2017) where applicable.
# All other work copyright Swizzin (2017)
# Licensed under GNU General Public License v3.0 GPL-3 (in short)
#
#   You may copy, distribute and modify the software as long as you track
#   changes/dates in source files. Any modifications to our software
#   including (via compiler) GPL-licensed code must also be made available
#   under the GPL along with build & install instructions.
#
#################################################################################

echo "Starting Swizzin installation"

if [[ $EUID -ne 0 ]]; then
    echo "Swizzin setup requires user to be root. su or sudo -s and run again ..."
    exit 1
fi

# checked before anything changes on the server (apt, the clone of swizzin)
# shellcheck disable=SC1091 # /etc/os-release is the server's file, not in the repo
os=$(. /etc/os-release && echo "$ID $VERSION_CODENAME")
if [[ ! $os =~ ^debian\ (bookworm|trixie)$ ]]; then
    echo "This release ($os) is not supported: swizzin-light runs on Debian 12 or 13"
    exit 1
fi
arch=$(dpkg --print-architecture)
if [[ $arch != amd64 ]]; then
    echo "$arch is not supported: swizzin-light runs on amd64 (x86_64) only"
    exit 1
fi

# nginx (www-data) and the apps read what the scripts create: under a hardened umask (077) sites answer 500
umask 022

export log=/root/logs/swizzin.log
mkdir -p /root/logs
touch "$log"

# Setting up /etc/swizzin
#shellcheck disable=SC2120
function _source_setup() {
    echo -e "...\tInstalling git"                                   # The one true dependency
    apt-get update -q >> "$log" 2>&1                                # Force update just in case sources were never pulled
    apt-get install -o DPkg::Lock::Timeout=600 git -y -qq >> "$log" # DO NOT PUT MORE DEPENDENCIES HERE
    echo -e "\tGit Installed"                                       # All dependencies go to scripts/update/10-dependencies.sh

    if [[ "$*" =~ '--local' ]]; then
        RelativeScriptPath=$(dirname "${BASH_SOURCE[0]}")
        if [[ ! -e /etc/swizzin ]]; then # If there is no valid file or dir there...
            ln -sr "$RelativeScriptPath" /etc/swizzin
            echo "The directory where the setup script is located is symlinked to /etc/swizzin"
        else
            touch /etc/swizzin/.dev.lock
            echo "/etc/swizzin/.dev.lock created"
        fi
        echo "Best of luck and please follow the contribution guidelines cheerio"
    elif [[ ! -e /etc/swizzin && ! -L /etc/swizzin ]] || [[ -d /etc/swizzin && -z $(ls -A /etc/swizzin) ]]; then
        echo -e "...\tCloning swizzin repo to localhost"
        # globals.sh, which sets git's limit for box, is not there yet
        GIT_TERMINAL_PROMPT=0 git -c http.lowSpeedLimit=1024 -c http.lowSpeedTime=60 clone https://github.com/3z3qu13l/swizzin-light.git /etc/swizzin >> "${log}" 2>&1 || {
            echo "Could not clone swizzin: see $log and run setup again"
            exit 1
        }
        echo -e "\tSwizzin cloned!"
    elif [[ ! -f /etc/swizzin/sources/globals.sh ]]; then
        echo "/etc/swizzin exists but is not a swizzin copy: move it away (or delete it) and run setup again"
        exit 1
    else
        echo -e "\tUsing the existing /etc/swizzin ($(git -C /etc/swizzin remote get-url origin 2> /dev/null))"
    fi

    ln -sfn /etc/swizzin/scripts/ /usr/local/bin/swizzin
    #shellcheck source=sources/globals.sh
    . /etc/swizzin/sources/globals.sh

    # Set correct permissions on swizzin files
    bash /etc/swizzin/scripts/update/04-setpermissions.sh
    echo
}
_source_setup "$@"

echo_log_only "$os on $arch"
function _option_parse() {
    # BOX_PASSWORD=<password> bash setup.sh: out of the process list, which every account can read
    if [[ -n $BOX_PASSWORD ]]; then pass=$BOX_PASSWORD; fi
    unset BOX_PASSWORD
    while test $# -gt 0; do
        case "$1" in
            --user)
                shift
                user="$1"
                echo_info "User = $user"
                ;;
            --pass | --password)
                shift
                pass="$1"
                [[ -n $pass ]] && echo_warn "Every account on this server can read a --pass in the process list while setup runs: give it as BOX_PASSWORD=<password> bash setup.sh, or in an --env file"
                ;;
            --skip-cracklib)
                export SKIPCRACKLIB=true
                echo_info "Cracklib will be skipped"
                ;;
            --domain)
                shift
                export LE_HOSTNAME="$1"
                export LE_DEFAULTCONF=yes
                export LE_BOOL_CF=no
                echo_info "Domain = $LE_HOSTNAME, Used in default nginx config = $LE_DEFAULTCONF"
                ;;
            --local)
                # _source_setup, which runs first, reads it
                ;;
            --test)
                export test=true
                echo_info "test = $test"
                ;;
            --env)
                shift
                if [[ ! -f $1 ]]; then
                    echo_error "File does not exist"
                    exit 1
                fi
                envfile="$1"
                # echo_info also writes to $log: mask the value of any line naming a secret (pass, token, key, _api, secret, claim; any case)
                echo_info "Parsing env variables from $envfile:\n$(grep -v '^#' "$envfile" | sed -E '/(pass|token|_api|key|secret|claim)/I s/=.*/=********/')"

                # anything which begins with a cap is exported; sourced, so quotes and trailing comments are bash's
                if grep -v '^#' "$envfile" | grep '^[A-Z]' -q; then
                    set -a
                    # shellcheck source=/dev/null # the admin's own env file
                    source <(grep -v '^#' "$envfile" | grep '^[A-Z]')
                    set +a
                fi

                # anything with a lowercase will get sourced
                if grep -v '^#' "$envfile" | grep '^[a-z]' -q; then
                    # shellcheck source=/dev/null # the admin's own env file
                    source <(grep -v '^#' "$envfile" | grep '^[a-z]') # | read -d $'\x04' name -
                fi

                # If packages were in env, make the installArray
                if [[ -n $packages ]]; then
                    readarray -td: installArray < <(printf '%s' "$packages")
                fi
                unattend=true
                export SKIPCRACKLIB=true
                ;;
            --unattend)
                unattend=true
                ;;
            --post-command)
                shift
                postcommand="$1"
                echo_info "Post-install command = \"$postcommand\""
                ;;
            -*)
                echo_error "Error: Invalid option: $1"
                exit 1
                ;;
            *)
                installArray+=("$1")
                ;;
        esac
        shift
    done

    # Generate a password if it is specifically empty, for a new master only
    if [[ -z $pass && -n ${pass+x} && ! -f /root/.master.info ]]; then
        pass="$(head /dev/urandom | tr -dc A-Za-z0-9 | head -c16)"
        echo_info "Generating random password"
        echo -e "\tPass = $pass"
    fi

    if [[ $unattend = "true" ]]; then
        # hushes errors that happen when no package is being
        touch /root/results
        touch /root/results2
    fi

    if [[ ${#installArray[@]} -gt 0 ]]; then
        echo_info "Application install picker will be skipped"
        priority=(nginx rtorrent qbittorrent)
        for i in "${installArray[@]}"; do
            #shellcheck disable=SC2199,SC2076
            if [[ " ${priority[@]} " =~ " ${i} " ]]; then
                echo "$i" >> /root/results
                echo_log_only "$i added to install queue 1"
            else
                echo "$i" >> /root/results2
                echo_log_only "$i added to install queue 2"
            fi
        done
    fi
}
# setup's own scratch files: a failed run leaves them, and the next run would install their apps too
rm -f /root/results /root/results2
_option_parse "$@"

# A run after a failure keeps the master the first one created: a second one would leave the first a sudo account swizzin no
# longer knows, or change the same one's system and web password but not its apps'
function _existing_master() {
    [[ -f /root/.master.info ]] || return 0
    local master
    master=$(_get_master_username)
    if [[ -z $master ]]; then
        echo_error "/root/.master.info names no user: put the master's user:password line back in it, then run setup again"
        exit 1
    fi
    # the file outlives the account when /root comes from a backup
    if ! id -u "$master" > /dev/null 2>&1; then
        echo_error "/root/.master.info names ${master}, who has no account on this server: move that file away, then run setup again"
        exit 1
    fi
    if [[ -n $user && $user != "$master" ]]; then
        echo_error "This server's master is ${master}, and setup does not change it: run setup again with --user ${master} (or user=${master} in the --env file) or none"
        # the app queues _option_parse just wrote for this run
        rm -f /root/results /root/results2
        exit 1
    fi
    if [[ -n $pass && $pass != "$(_get_user_password "$master")" ]]; then
        echo_warn "The password given is not used: ${master} keeps their password. box chpasswd ${master} changes it everywhere"
    fi
    echo_info "Using the existing master ${master}"
    user=$master
    pass=
    unset pass
}
_existing_master

_os() {
    if [ ! -d /install ]; then mkdir /install; fi
    if [ ! -d /root/logs ]; then mkdir /root/logs; fi
}

function _preparation() {
    echo_info "Preparing system"
    # shellcheck disable=SC2119 # its arguments are optional, none needed here
    apt_update # Do this because sometimes the system install is so fresh it's got a good stam but it is "empty"
    # shellcheck disable=SC2119 # its arguments are optional, none needed here
    apt_upgrade

    if ! bash /etc/swizzin/scripts/update/10-dependencies.sh; then
        echo_error "Dependencies failed to install\nPlease review the log file and try again."
        exit 1
    fi

    bash /etc/swizzin/scripts/update/07-ptrace.sh
    bash /etc/swizzin/scripts/update/08-bbr.sh
    bash /etc/swizzin/scripts/update/11-fail2ban.sh

    # with its own section: /etc/systemd/system.conf may be missing, and a line added there outside [Manager] is ignored
    mkdir -p /etc/systemd/system.conf.d
    printf '[Manager]\nDefaultLimitNOFILE=500000\n' > /etc/systemd/system.conf.d/swizzin-nofile.conf
    echo_progress_done "Setup succesful"
    echo
}

function _intro() {
    whiptail --title "Swizzin seedbox installer" --msgbox "Yo, what's up? Let's install this swiz." 7 43
}

# _adduser: creates the master, with sudo, their web login and what their home needs. Exits when it cannot
function _adduser() {
    local SETUP_USER=true
    echo_info "Creating master user"
    username_check
    if id -u "$user" > /dev/null 2>&1; then
        echo_info "The user ${user} is already on this server: they become swizzin's"
        if [[ $unattend != true ]] && ! _no_terminal; then
            ask "Continue setting up user?" Y || exit 1
        fi
    fi
    UNATTEND=$unattend password_check
    if ! id -u "$user" > /dev/null 2>&1 && ! useradd "$user" -m -s /bin/bash >> "$log" 2>&1; then
        echo_error "Could not create the user ${user} (see $log)"
        exit 1
    fi
    if ! chpasswd <<< "${user}:${pass}" >> "$log" 2>&1; then
        echo_error "Could not set the password of ${user} (see $log)"
        exit 1
    fi
    if ! _htpasswd_set /etc/htpasswd "$user" <<< "$pass"; then
        echo_error "Could not write the web login of ${user} (see $log)"
        exit 1
    fi
    _htpasswd_perms /etc/htpasswd
    chmod 750 "/home/${user}"
    _home_acl "$user" >> "$log" 2>&1 || echo_warn "Could not set an ACL on /home/${user}, its web download listings will be refused"
    _home_private "$user" >> "$log" 2>&1
    echo "D /run/${user} 0750 ${user} ${user} -" > "$(_user_tmpfiles "$user")"
    systemd-tmpfiles "$(_user_tmpfiles "$user")" --create >> "$log" 2>&1
    usermod -a -G sudo "$user"
    # last: it makes them the master, whom the next run keeps
    if ! _write_info "$user" "$pass"; then
        echo_error "Could not write /root/.master.info"
        exit 1
    fi
    unset pass
    echo_success "User ${user} created"
}

# _choices: asks which apps to install, in the order of their installs: rTorrent before ruTorrent, its interface
function _choices() {
    local app options=()
    for app in rtorrent rutorrent qbittorrent filebrowserquantum jellyfin vsftpd swizdash letsencrypt ffmpeg; do
        [[ -f /install/.$app.lock ]] || options+=("$app" '""')
    done
    whiptail --title "Install Software" --checklist --noitem --separate-output "Choose your apps. nginx is always installed." 17 40 9 "${options[@]}" 2> /root/results || exit 1
}

# _check_results: queues nginx, which every app is served by, before the apps, and settles apache2, which holds its ports
function _check_results() {
    local queued
    [[ ! -f /install/.nginx.lock ]] || return 0
    queued=$(grep -vxs nginx /root/results)
    printf '%s\n' nginx "$queued" > /root/results
    sed -i '/^nginx$/d' /root/results2 2> /dev/null
    [[ -n $(pidof apache2) ]] || return 0
    # exported for the nginx install, which asks otherwise. Unattended: disabled, which can be undone
    if [[ -n $apache2 && ! $apache2 =~ ^(purge|disable)$ ]]; then
        echo_warn "apache2 must be purge or disable: \"$apache2\" is read as disable"
        export apache2=disable
    elif [[ -n $apache2 || $unattend == "true" ]]; then
        export apache2=${apache2:-disable}
    elif (whiptail --title "apache2 conflict" --yesno --yes-button "Purge it!" --no-button "Disable it" "WARNING: The installer has detected that apache2 is already installed. To continue, the installer must either purge apache2 or disable it." 8 78); then
        export apache2=purge
    else
        export apache2=disable
    fi
}

function _install() {
    begin=$(date +"%s")
    if [[ -s /root/results ]]; then
        # shellcheck disable=SC2046 # one app per word: the splitting also drops the empty lines
        if UNATTEND="$unattend" bash /etc/swizzin/scripts/box install $(< /root/results); then rm /root/results; else install_failed=true; fi
        showTimer=true
    fi
    if [[ -s /root/results2 ]]; then
        # shellcheck disable=SC2046 # one app per word: the splitting also drops the empty lines
        if UNATTEND="$unattend" bash /etc/swizzin/scripts/box install $(< /root/results2); then rm /root/results2; else install_failed=true; fi
        showTimer=true
    fi
    termin=$(date +"%s")
    difftimelps=$((termin - begin))
    [[ $showTimer = true ]] && echo_info "Package installation took $((difftimelps / 60)) minutes and $((difftimelps % 60)) seconds"
}

function _post() {
    echo
    echo

    user=$(_get_master_username)

    #shellcheck source=sources/functions/utils
    . /etc/swizzin/sources/functions/utils
    ip=$(server_ip)
    # shellcheck disable=SC2016 # matches the literal line $PATH:...
    if ! grep -q -ow '^export PATH=$PATH:/usr/local/bin/swizzin$' ~/.bashrc; then
        echo "export PATH=\$PATH:/usr/local/bin/swizzin" >> /root/.bashrc
    fi
    _install_sudoers swizzin-path "Defaults secure_path = /usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin/swizzin" ||
        echo_warn "Could not write /etc/sudoers.d/swizzin-path: sudo box will not find box, use sudo /usr/local/bin/swizzin/box"

    if [[ $install_failed == true ]]; then
        echo_warn "Swizzin is installed, but some apps are not: see the errors above, then box install <app> to retry"
    else
        printf '%s' "$term_bell"
        echo_success "Swizzin installation complete!"
    fi
    if [[ -f /install/.nginx.lock ]]; then
        echo_info "Seedbox can be accessed at https://${ip}"
        echo_info "The root address answers 403 forbidden: open each app at its own path$([[ -f /install/.swizdash.lock ]] && echo ', or swizdash below')"
        if [[ -f /install/.swizdash.lock ]]; then
            echo_info "swizdash is at https://${ip}:$(grep -oP 'listen \K[0-9]+' /etc/nginx/sites-enabled/swizdash | head -1), log in with your swizzin password"
        fi
    fi

    if [[ -f /var/run/reboot-required ]]; then
        echo_warn "The server requires a reboot to finalise this installation. Please reboot now."
    else
        echo_info "You can now use the box command to manage swizzin features, e.g. \`box install swizdash\`"
    fi
    echo_docs getting-started/box-basics
    #
    # Run the bash_completion installer from the update folder
    bash /etc/swizzin/scripts/update/bash_completion.sh
}

_run_tests() {
    if [[ $test = "true" ]] || [ -f /etc/swizzin/.test.lock ]; then
        bash /etc/swizzin/scripts/box test || return 1
    fi

}

_run_post() {
    if [[ -n $postcommand ]]; then
        echo_progress_start "Executing post-install commands"
        if bash -c "$postcommand"; then
            echo_progress_done "Post-install commands finished"
        else
            echo_warn "Post-install commands failed"
            return 1
        fi
    fi
}

_os
_preparation
## If install is attended, do the nice intro
if [[ $unattend != "true" ]]; then
    if [[ -z "$user" ]] && [[ -z "$pass" ]]; then # If password AND username are empty
        _intro
    fi
fi

[[ -f /root/.master.info ]] || _adduser
#If setup is attended and there are no choices, go get some apps
if [[ $unattend != "true" ]] && [[ ${#installArray[@]} -eq 0 ]]; then _choices; fi
_check_results
_install
_post
_run_post || setup_failed=true
_run_tests || setup_failed=true
[[ $install_failed != true && $setup_failed != true ]] || exit 1

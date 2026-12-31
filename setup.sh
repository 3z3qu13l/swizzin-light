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
install -d -m 700 /root/logs
touch "$log"

# Setting up /etc/swizzin
#shellcheck disable=SC2120
function _source_setup() {
    if ! command -v git > /dev/null; then
        echo -e "...\tInstalling git" # the other dependencies: scripts/update/10-dependencies.sh
        apt-get update -q >> "$log" 2>&1
        apt-get install -o DPkg::Lock::Timeout=600 git -y -qq >> "$log"
        echo -e "\tGit Installed"
    fi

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
    local given=$BOX_PASSWORD
    if [[ -n $given ]]; then pass=$given; fi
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
                # echo_info also writes to $log: mask the value of any line naming a secret (pass, token, key, _api, secret, claim, alerts_url; any case)
                echo_info "Parsing env variables from $envfile:\n$(grep -v '^#' "$envfile" | sed -E '/(pass|token|_api|key|secret|claim|alerts_url)/I s/=.*/=********/')"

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

                # an empty one, as in the example, does not replace it
                if [[ -z $pass && -n $given ]]; then pass=$given; fi

                # If packages were in env, make the installArray
                if [[ -n $packages ]]; then
                    read -ra installArray <<< "${packages//:/ }"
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
        pass=$(_random_password)
        # not shown: a host that runs setup on its own keeps what it prints
        echo_info "No password given: one is made, read it in /root/.master.info once setup is done"
    fi

    if [[ ${#installArray[@]} -gt 0 ]]; then echo_info "Application install picker will be skipped"; fi

    if [[ -n $AUTO_UPDATES && ! $AUTO_UPDATES =~ ^(yes|no)$ ]]; then
        echo_error "AUTO_UPDATES must be yes or no, not \"$AUTO_UPDATES\""
        exit 1
    fi
    # out of the environment of all that setup starts: whoever has the address can write there
    alerts_url=${ALERTS_URL-}
    unset ALERTS_URL
    #shellcheck source=sources/functions/alerts
    . /etc/swizzin/sources/functions/alerts
    if [[ -n $alerts_url ]] && ! alerts_url_ok "$alerts_url"; then
        echo_error "ALERTS_URL must start with https://, without a space, a quote or a backslash"
        exit 1
    fi
}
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

function _preparation() {
    mkdir -p /install
    echo_info "Preparing system"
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

# _choices: asks which apps to install, those there are not yet
function _choices() {
    local app names=()
    for app in rtorrent rutorrent qbittorrent filebrowserquantum jellyfin vsftpd swizdash letsencrypt ffmpeg; do
        [[ -f /install/.$app.lock ]] || names+=("$app")
    done
    checklist "Install Software" "Choose your apps. nginx is always installed." "${names[@]}" || exit 1
    installArray=("${result[@]}")
}

# _choose_updates: sets AUTO_UPDATES, asked before the installs, which can take an hour. Left empty when a run before this one
# settled it. Unattended: yes
function _choose_updates() {
    #shellcheck source=sources/functions/autoupdates
    . /etc/swizzin/sources/functions/autoupdates
    [[ -z $AUTO_UPDATES && ! -f $auto_updates_conf ]] || return 0
    AUTO_UPDATES=yes
    [[ $unattend != true ]] || return 0
    ask "Install the security updates of Debian, Jellyfin and Node.js every day? One of Jellyfin restarts it" Y || AUTO_UPDATES=no
}

# _upkeep: the daily updates and the alerts, after the apps: neither runs in the middle of an install
function _upkeep() {
    local switch=on
    if [[ -n $AUTO_UPDATES ]]; then
        if [[ $AUTO_UPDATES == no ]]; then switch=off; fi
        bash /etc/swizzin/scripts/box auto-updates "$switch" || setup_failed=true
    fi
    [[ -z $alerts_url ]] || ALERTS_URL=$alerts_url bash /etc/swizzin/scripts/box alerts on || setup_failed=true
}

# _settle_apache: settles apache2, which holds nginx's ports, unless the nginx install can ask
function _settle_apache() {
    [[ ! -f /install/.nginx.lock && -n $(pidof apache2) ]] || return 0
    # exported for the nginx install. Unattended: disabled, which can be undone
    if [[ -n $apache2 && ! $apache2 =~ ^(purge|disable)$ ]]; then
        echo_warn "apache2 must be purge or disable: \"$apache2\" is read as disable"
        export apache2=disable
    elif [[ -n $apache2 || $unattend == "true" ]]; then
        export apache2=${apache2:-disable}
    fi
}

# _install: installs the apps chosen, rTorrent before ruTorrent, its interface, and nginx first, alone too
function _install() {
    local app apps=() begin=$SECONDS took
    for app in "${installArray[@]}"; do
        if [[ $app == rtorrent ]]; then apps=("$app" "${apps[@]}"); elif [[ -n $app ]]; then apps+=("$app"); fi
    done
    [[ -f /install/.nginx.lock ]] || apps=(nginx "${apps[@]}")
    ((${#apps[@]})) || return 0
    UNATTEND="$unattend" bash /etc/swizzin/scripts/box install "${apps[@]}" || install_failed=true
    took=$((SECONDS - begin))
    echo_info "Package installation took $((took / 60)) minutes and $((took % 60)) seconds"
}

function _post() {
    echo
    echo

    user=$(_get_master_username)

    #shellcheck source=sources/functions/nginx
    . /etc/swizzin/sources/functions/nginx
    ip=$(server_ip)
    # shellcheck disable=SC2016 # matches the literal line $PATH:...
    if ! grep -q -ow '^export PATH=$PATH:/usr/local/bin/swizzin$' ~/.bashrc; then
        echo "export PATH=\$PATH:/usr/local/bin/swizzin" >> /root/.bashrc
    fi
    _install_sudoers swizzin-path "Defaults secure_path = /usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin/swizzin" ||
        echo_warn "Could not write /etc/sudoers.d/swizzin-path: sudo box will not find box, use sudo /usr/local/bin/swizzin/box"

    if [[ $install_failed == true ]]; then
        echo_warn "Swizzin is installed, but some apps are not: see the errors above, then box install <app> to retry"
    elif [[ $setup_failed == true ]]; then
        echo_warn "Swizzin is installed, but the daily updates or the alerts are not on: see the errors above, then box auto-updates on or box alerts on to retry"
    else
        printf '%s' "$term_bell"
        echo_success "Swizzin installation complete!"
    fi
    if [[ -f /install/.nginx.lock ]]; then
        echo_info "Seedbox can be accessed at https://${ip}"
        echo_info "The root address answers 403 forbidden: open each app at its own path$([[ -f /install/.swizdash.lock ]] && echo ', or swizdash below')"
        if [[ -f /install/.swizdash.lock ]]; then
            echo_info "swizdash is at https://${ip}:$(nginx_conf_port /etc/nginx/sites-enabled/swizdash), log in with your swizzin password"
        fi
    fi

    if [[ -f /var/run/reboot-required ]]; then
        echo_warn "The server requires a reboot to finalise this installation. Please reboot now."
    else
        echo_info "You can now use the box command to manage swizzin features, e.g. \`box install swizdash\`"
    fi
    echo_docs The-box-commands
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
_choose_updates
_settle_apache
_install
_upkeep
_post
_run_post || setup_failed=true
_run_tests || setup_failed=true
[[ $install_failed != true && $setup_failed != true ]] || exit 1

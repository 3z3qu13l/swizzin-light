#!/bin/bash
# fail2ban's jail of SSH, on every server (setup.sh and box update)

#shellcheck source=sources/functions/fail2ban
. /etc/swizzin/sources/functions/fail2ban
f2b_sshd_jail_write

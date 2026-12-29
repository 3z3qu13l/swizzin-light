# Rules for the scripts

swizzin-light runs as root on a server where a hacked app, a planted file or a cut connection can do harm. Each rule applies to every app: a change that fixes one occurrence fixes or lists the others.

## Privileges

- Root never runs `chown -R` or `chmod -R` on a tree an account can write: a planted link sends it to a system file. Use `root_own_tree`, or `find … -execdir chown -h`. Root reads and writes in the home only as its owner (`_as_user`, `_rewrite_file`, `_write_user_file`).
- A secret never goes on a command line, which every account reads in the process list: that includes showing it (`whiptail --msgbox "$pw"`). Use stdin, an environment variable, `curl -K -`, or a root-only temp file.
- The user's password also opens SSH and sudo. nginx never passes it on to an app: a location behind `auth_basic` clears the header (`proxy_set_header Authorization "";`, `fastcgi_param HTTP_AUTHORIZATION "";`), and a protected prefix never answers 401 on its bare path (`nginx_bare_redirect`): the browser would then send the password to the whole site. An app whose login is open to the Internet, without the site's in front, gets a password of its own (`_own_password`), and the install prints its file, not its value.
- Every service unit gets `unit_sandbox`, or a `# no-sandbox: <reason>` line, and `unit_hide_keys`, or a `# keys-visible: <reason>` line. `check_units.py` refuses a unit with neither.
- A unit's `SystemCallFilter` covers every command its root helper runs through sudo, which inherits it, and always comes with `SystemCallErrorNumber=EPERM`. A `ReadWritePaths` folder that may be emptied (`/var/log` under log2ram) has a `-` in front.
- 127.0.0.1 is every local account: a port nginx hands requests to is in `_local_guard_entries`. A uid rule never relies on `meta skuid !=` alone: a packet without a socket matches no uid test. Accept the allowed uids, then drop.
- What a script creates is readable by every account (`umask 022`): a file that holds a secret gets its own mode (`umask 077` in a subshell, `install -m 600`).
- An app account has its own group, never `nogroup`.
- sudo rules run as `(root)` only, for fixed commands, and go through `_install_sudoers`.
- A path built from the user's name (in /etc, /run, /var) carries a swizzin- prefix, or the name is refused when that path exists.
- Text that comes from a user or a file is printed with `%s`, never as a printf format or through `echo -e`.
- A value read from a user's file never goes in `[[ … -lt … ]]`, `(( ))` or an array index before a check: bash evaluates it as code. A port goes through `_valid_port`.

## Shared state and races

- `/etc/htpasswd`, sudoers and the nginx confs change only under box's lock.
- Never delete a config nginx serves and then write it again: rewrite it in place, and reload nginx once at the end of a batch (`SWIZZIN_NGINX_BATCH`).
- `box update` never writes a conf the admin may have changed: it names it (`nginx_confs_stale`), or changes one line of it (`nginx_edit_confs`).
- The default site serves `/srv` as plain files: an app that keeps data there closes its folder when its own conf goes.
- A package whose install starts its service on its defaults has its units masked during apt (`apt_install_masked`), or goes through `firststart_offline`.

## Installs and upgrades

- An upgrade goes through `release_swap`, or says why not on a `# no-rollback:` line. A failed upgrade never leaves the service stopped.
- A script that stops a service to start it again ignores a Ctrl-C and a lost SSH session in between (`while_stopped`, `release_swap`, or `trap '' INT HUP TERM` in a subshell).
- A removal has apt remove the package first, then takes the rest away: when apt refuses, the app stays as it was.
- A drop-in that passes options to a package's service over its config first checks which of the admin's settings they replace, and refuses. When the service does not start with it, the drop-in goes and the service is started again.
- A step moved from a sourced function to a `bash <script>` call needs `|| exit 1`: its `exit` no longer ends the caller.
- An install can run again after a failure at any step. State that says "done" (swizdb keys, locks) is written only once the step succeeded.
- swizzin edits only the keys it owns in an app's config file. It never rebuilds the file: the admin's other settings would vanish. An install that has to write a fresh one (rTorrent, qBittorrent) finds the former one set aside by the removal (`_set_aside`).
- Before purging packages, check `apt_dependants`: when other packages need them, keep them and say so.
- A removal that keeps an app's data keeps its system account too: the next system account would get the freed uid, and own the data.
- A backup copy whose restore failed is never deleted by the exit cleanup: `tmp_cleanup_keep`, and print its path.
- A health check reads the port the app listens on from its config.
- No `-march=native`: a build crashes once the server or its VM moves to another CPU.

## Turning on a protection

Before turning on a check (CSRF, login limit, HSTS, a stricter permission), list every client that is not a browser: API clients, phone apps, swizdash, `box test`. Check each one still works. Say in the CHANGELOG what cannot be undone (HSTS stays in browsers for its whole max-age).

Never `return` in an nginx location meant to be protected: `return` runs before `auth_basic`, which then never asks.

## Tests

- A `box test` that finds nothing to check fails or warns; it never passes.
- A test sends what real clients send: an API client sends no `Origin`, a browser always does.
- A check that a password is refused treats an unclear answer (429, no answer) as a failure, never as a refusal.
- A test never runs `pgrep -f` on a pattern its own command line contains.

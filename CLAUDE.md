# swizzin-light

A seedbox for one user on Debian (12, 13) and amd64, reduced from `3z3qu13l/swizzin`. Its scope is closed: the apps of the README, no second user, no other system. Do not bring back what was left out.

## Review

In this repository the review agent is the **`review`** subagent (`.claude/agents/review.md`). Use it when a review is requested and before any PR, in place of any other reviewer.

## Pull requests

Before every `git push`, run `python -m pre_commit run --all-files` after committing, and push only when it passes (plus `python -m unittest discover -s tests/python` when Python changed): CONTRIBUTING, "Before pushing".

PR title and description in English, like commit messages, the title in commit format.

## Contracts

- swizdash (`3z3qu13l/swizzin-dashboard`) sources `sources/functions/users` for `_get_user_list` and `_get_user_password`, runs `box install|remove`, lists `scripts/{install,remove,upgrade}`, and knows the units `rtorrent@<user>` and `qbittorrent@<user>`. It starts nothing while a process of root's has `/usr/local/bin/swizzin/install/`, `remove/` or `upgrade/` in its command line: `box` runs these scripts by that path.
- Paths and formats are swizzin's (`/etc/swizzin`, `/install/.<app>.lock`, `/root/.master.info`, the swizdb keys): keep them unless a change needs otherwise.

## Clean code

`.claude/rules/scripts.md` holds the rules every script follows. Read it before writing or reviewing a script.

- Remove the dead code a change leaves behind, and point out any other found on the way.
- Reuse or extract a shared helper rather than copy a block. A helper file has a header line, a shared function a comment on its arguments and effect.
- Keep README, CONTRIBUTING, `docs/test-matrix.md`, `unattended.example.env` and `box help` in line with the code.

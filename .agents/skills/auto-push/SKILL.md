---
name: auto-push
description: Turn automatic pushing of the agent's own commits on or off per repository, and check whether a push is currently allowed. Use when the user says "auto-push on", "auto-push off", "turn on/off auto push", "push automatically after commit", "stop pushing for me", or asks whether pushing is enabled. Also consult it before pushing any commit you made yourself.
compatibility: Requires Bash and git. Stores the switch in git config (bk.autopush); no network access except the git push itself, and no credentials are read or stored.
---

# Auto-push switch

A per-repo flag that records whether the user has pre-approved you pushing your own
commits. It changes **your behavior**; it does not install a git hook.

Resolve `<skill-dir>` from the path this `SKILL.md` was loaded from; do not assume
the current working directory.

```bash
bash <skill-dir>/scripts/autopush.sh status              # state, branch, remote, verdict
bash <skill-dir>/scripts/autopush.sh on  [--allow-protected]
bash <skill-dir>/scripts/autopush.sh off
bash <skill-dir>/scripts/autopush.sh on|off --global     # default for repos with no local value
bash <skill-dir>/scripts/autopush.sh check               # exit 0 allowed · 1 off · 2 blocked
bash <skill-dir>/scripts/autopush.sh push                # check, then a plain `git push`
bash <skill-dir>/scripts/autopush.sh -C <repo> status    # act on another repo
```

## Rules

- **Default is OFF.** Absent a value, or when `check` exits 1, do not push: finish the
  commit and tell the user it is local. Push only when the user asks in that turn.
- **Turn it on only when asked.** "auto-push on" means this repo (local config).
  Use `--global` only if the user says all repos. Never turn it on to be convenient.
- **After each commit you made**, when the switch is on, run `autopush.sh push`
  instead of a bare `git push`; it re-checks the switch every time.
- **Exit 2 is a stop, not a retry.** Report the reason (protected branch, detached
  HEAD, missing remote, credentials embedded in the remote URL). Do not work around
  it by pushing by hand. Protected branches (`main master develop trunk production
  prod release/*`, plus any `bk.autopush-protected` values) need the user to run
  `on --allow-protected` explicitly.
- **Never force.** No `--force`, `--force-with-lease`, deleting remote branches, or
  rewriting pushed history under this switch; those always need explicit approval.
- Before the first push of a session, read the remote URL from `status` and confirm
  it is the real remote — not a proxy-substituted or unexpected one.
- Auto-push only covers commits **you** made in this task. It is not permission to push
  other people's unpushed work or unrelated local branches.
- If the `repo-sanitize` skill is installed, scan before the push when the diff may
  contain secrets; a finding turns this into a stop.

## Reporting

After `on`/`off`, run `status` and show the verdict line so the user can see the
effective state and where it came from (`repo`, `global` or `default`).

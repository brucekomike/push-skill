# auto-push-skill

Portable [Agent Skills](https://agentskills.io) package with one skill, `auto-push`:
a per-repository switch that tells an agent whether it may push its own commits.

```bash
bash install.sh                                   # or install a bk-skills bundle
bash ~/.agents/skills/auto-push/scripts/autopush.sh on      # this repo
bash ~/.agents/skills/auto-push/scripts/autopush.sh status
bash ~/.agents/skills/auto-push/scripts/autopush.sh off
```

- **Off by default.** The state is git config `bk.autopush` (repo-local first, then
  `--global`), so it lives in `.git/config` and is never committed.
- `push` re-checks the switch and then runs a plain `git push` — never forced.
- Blocked, with a reason, on: protected branches (unless `on --allow-protected`),
  detached HEAD, a missing remote, or a remote URL that embeds credentials.
- Holds no credentials and reads none.

Requires Bash and git. Layout: `.agents/skills/auto-push/{SKILL.md,scripts/autopush.sh}`.

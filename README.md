# git-policy-skill

Portable [Agent Skills](https://agentskills.io) package with one skill, `git-policy`: a
**workspace policy** governing **commit**, **merge**, **push**, and **pre-push sanitize** checks
across every repository under a workspace.

```bash
bash install.sh                                                       # or install a bk-skills bundle
bash ~/.agents/skills/git-policy/scripts/policy.sh on --root ~/Workspace  # creates ~/Workspace/.config/.git-policy.sh
bash ~/.agents/skills/git-policy/scripts/policy.sh off                    # disable; `on` restores your edits
```

- **The file is the switch.** `<workspace-root>/.config/.git-policy.sh` (with legacy fallback to
  `.config/.push.sh`) is found by walking up from the current directory. One file covers every repo
  under the workspace.
- **Orthogonal flags:** `COMMIT_MODE` (`ask` | `auto`), `MERGE_MODE` (`ask` | `auto`),
  `PUSH_MODE` (`ask` | `auto`, **defaults to `ask`**), and `SANITIZE_MODE` (`auto` | `ask` | `skip`)
  with `SANITIZE_SKIP_REPOS` for full-private repos that do not require sanitizing.
- **Built for solo work on `main`/`master`.** Commit/push policy applies on `POLICY_BRANCHES`
  (default `main master`) and stays quiet in git worktrees and on other branches, where parallel
  agents normally work.
- **Branch merging (`merge.sh`):** Governs feature-branch merges via `MERGE_MODE` (with `MK_MERGE`
  fallback), never pushes, never deletes branches, and never forces.

The file holds no secrets, so it is safe inside a git tree; ignore `.config/` if you prefer.

Requires Bash 4+, git and the bk-skills shared loader (`~/.config/skill-config/loader.sh`).
Layout: `.agents/skills/git-policy/{SKILL.md,scripts/policy.sh,scripts/merge.sh}`.

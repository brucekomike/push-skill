---
name: git-policy
description: Workspace git policy governing commit, merge, push, and pre-push sanitize checks. Creates or removes <workspace-root>/.config/.git-policy.sh and merges feature branches via merge.sh. Use when the user says "turn on/off git policy", "ask me before pushing", "auto commit/merge", "skip sanitize for this repo", or after finishing a feature or worker branch in a workspace.
compatibility: Requires Bash 4+, git and the shared skill-config loader (~/.config/skill-config/loader.sh, from a bk-skills bundle). No network access except git push itself; reads and stores no credentials.
---

# Git Policy

The file **`<workspace-root>/.config/.git-policy.sh`** (with legacy fallback to `.config/.push.sh`)
governs **commit**, **merge**, **push**, and **sanitize** behavior across every git repo under that
workspace root. It is found by walking up from the current directory, so **being in the workspace
selects it**.

Resolve `<skill-dir>` from the path this `SKILL.md` was loaded from; do not assume the current
working directory. Run from inside the repo you are working in.

```bash
bash <skill-dir>/scripts/policy.sh on  [--root <workspace-root>]          # create .config/.git-policy.sh
bash <skill-dir>/scripts/policy.sh off [--root <workspace-root>]          # disable (kept as .git-policy.sh.off)
bash <skill-dir>/scripts/policy.sh strap [--root <workspace-root>]        # (re)write the AGENTS.md notice
bash <skill-dir>/scripts/policy.sh status                                 # active policy, modes, and verdict
bash <skill-dir>/scripts/policy.sh decide [commit|merge|push|sanitize]    # ASK/AUTO/NONE/SKIP/BLOCK + exit code
bash <skill-dir>/scripts/policy.sh summary                                # read-only: changes + unpushed commits
bash <skill-dir>/scripts/policy.sh push [--approved]                      # plain git push, never forced

bash <skill-dir>/scripts/merge.sh policy [--repo DIR]                     # effective MERGE_MODE (ask|auto)
bash <skill-dir>/scripts/merge.sh branch <feature> [--repo DIR] [--approved]
```

## Defaults and the file

`policy.sh on` writes this to `<workspace-root>/.config/.git-policy.sh` (it holds no secrets):

```bash
COMMIT_MODE="ask"              # ask | auto
MERGE_MODE="ask"               # ask | auto
PUSH_MODE="ask"                # ask | auto (default: ask — never push without asking)
SANITIZE_MODE="auto"           # auto | ask | skip
SANITIZE_SKIP_REPOS=""         # space-separated repo names/paths (e.g. private repos) to skip
POLICY_BRANCHES="main master"  # commit/push signal applies on these branches only
POLICY_REMOTE="origin"
POLICY_WORKTREES="skip"        # stay quiet in git worktrees (parallel agents)
```

`PUSH_MODE` defaults to **`ask`** so nothing is pushed without explicit approval unless the user
explicitly sets `PUSH_MODE="auto"`.

## The AGENTS.md notice (sessions without this skill activated)

`on`, `off`, and `strap` maintain a **managed notice block** in `<workspace-root>/AGENTS.md`
(markers `<!-- >>> git-policy (managed by policy.sh) >>> -->` … `<!-- <<< git-policy <<< -->`),
providing always-on context for future sessions. Never hand-edit inside the markers.

## When you finish implementing a feature

1. Run `policy.sh decide sanitize`:
   - `AUTO` → run `repo-sanitize`'s `scan.py` (if installed) before committing/pushing; hold on findings.
   - `ASK` → ask whether to run `repo-sanitize` first.
   - `SKIP` → repo is in `SANITIZE_SKIP_REPOS` or `SANITIZE_MODE=skip`; skip sanitize.
2. Run `policy.sh decide commit`:
   - `AUTO` → stage only the files for the feature you implemented and commit.
   - `ASK` → wait for user approval before committing.
   - `NONE` / `SKIP` / `BLOCK` → leave changes uncommitted and report why if blocked.
3. Run `policy.sh decide push`:
   - `ASK` → run `policy.sh summary`, summarize changes, and **ask whether to push** (`policy.sh push --approved` after yes).
   - `AUTO` → `policy.sh push` (no `--approved` needed).
   - `NONE` / `SKIP` / `BLOCK` → do not push; report reason if `BLOCK`.

## When merging a feature branch

Use `merge.sh` (replaces the legacy `mission-kickoff` `merge.sh`):
- `MERGE_MODE="ask"` (or `MK_MERGE="ask"`) → ask first, then `merge.sh branch <feature> --repo <repo> --approved`.
- `MERGE_MODE="auto"` → `merge.sh branch <feature> --repo <repo>` once verified and conflict-free.
- `merge.sh` never pushes, never deletes the branch, and never forces.

## Rules

- **Never push without the answer** when `PUSH_MODE` is `ask`.
- **Never force-push**, delete remote branches, or rewrite pushed history under this policy.
- Before the first push of a session, verify the remote URL shown by `status` is real and has no embedded credentials.

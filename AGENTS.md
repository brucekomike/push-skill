# git-policy-skill

Provides the `git-policy` Agent Skill (`.agents/skills/git-policy/`), installed by `install.sh` and
bundled by bk-skills. Its policy file is `<workspace-root>/.config/.git-policy.sh`, resolved by the
shared skill-config loader (prefix `GIT_POLICY`, with legacy `PUSH` fallback).

## Invariants when editing

- **The file's existence is the switch.** No file, no policy: `decide` must say `NONE`.
- **`PUSH_MODE` defaults to `ask` and never pushes on its own.** `push` must keep requiring `--approved` in `ask` mode.
- **`MERGE_MODE` defaults to `ask` and `merge.sh` never pushes or forces.**
- **Never add force-push, remote-branch deletion or history rewriting** to `policy.sh` or `merge.sh`.
- The loader's legacy `$PWD/config.sh` and global fallbacks must not count as a signal;
  only `*/.config/.git-policy.sh` (or `.push.sh` / explicit `$GIT_POLICY_CONFIG`) does (`find_signal`).
- `on` must never guess `$HOME` or `/` as the workspace root; it asks for `--root`.
- Exit codes are the interface: `policy.sh decide` → 0 ASK/AUTO · 1 NONE · 2 SKIP · 3 BLOCK; `merge.sh` → 0 merged · 2 refused/usage · 4 conflict.
- Never print a remote URL unmasked. No credentials or real project names in docs/scripts.

## Validation

`bash -n .agents/skills/git-policy/scripts/policy.sh .agents/skills/git-policy/scripts/merge.sh`,
then test in a throwaway workspace: no policy, `on --root`, `decide commit|merge|push|sanitize`,
`SANITIZE_SKIP_REPOS`, `merge.sh policy`, `merge.sh branch`, `ask` vs `--approved`, worktree,
detached HEAD, credentialed remote, `off`/`on` restore.

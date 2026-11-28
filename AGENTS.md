# push-skill

Provides the `push` Agent Skill (`.agents/skills/push/`), installed by `install.sh` and
bundled by bk-skills. Its signal is `<workspace-root>/.config/.push.sh`, resolved by the
shared skill-config loader (prefix `PUSH`).

## Invariants when editing

- **The file's existence is the switch.** No file, no signal: `decide` must say `NONE`.
- **`ask` mode never pushes on its own.** `push` must keep requiring `--approved` there.
- **Never add force-push, remote-branch deletion or history rewriting** to `push.sh`.
- The loader's legacy `$PWD/config.sh` and global fallbacks must not count as a signal;
  only `*/.config/.push.sh` or an explicit `$PUSH_CONFIG` does (`find_signal`).
- `on` must never guess `$HOME` or `/` as the workspace root; it asks for `--root`.
- Exit codes are the interface: 0 ASK/AUTO · 1 NONE · 2 SKIP · 3 BLOCK.
- Never print a remote URL unmasked. No credentials or real project names in docs/scripts.

## Validation

`bash -n .agents/skills/push/scripts/push.sh`, then in a throwaway workspace: no signal, `on`
without a root, `on --root`, ask vs `--approved`, feature branch, worktree, detached HEAD,
credentialed remote, `off`/`on` restore.

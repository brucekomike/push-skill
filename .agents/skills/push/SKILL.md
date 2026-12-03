---
name: push
description: Workspace signal that makes the agent ask the user whether to commit and push after it finishes implementing a feature. Creates or removes <workspace-root>/.config/.push.sh. Use when the user says "turn on/off push", "ask me before pushing", "ask me to commit and push when done", "stop asking about push", or after you finish implementing a feature in a workspace and need to know whether to offer a commit and push.
compatibility: Requires Bash 4+, git and the shared skill-config loader (~/.config/skill-config/loader.sh, from a bk-skills bundle). No network access except the git push itself; reads and stores no credentials.
---

# Push signal

The file **`<workspace-root>/.config/.push.sh`** is the signal. While it exists, every git
repo under that workspace root follows it; remove it and the signal is off. It is found by
walking up from the current directory, so **being in the workspace selects it**.

Resolve `<skill-dir>` from the path this `SKILL.md` was loaded from; do not assume the
current working directory. Run from inside the repo you are working in.

```bash
bash <skill-dir>/scripts/push.sh on  [--root <workspace-root>]   # create the signal
bash <skill-dir>/scripts/push.sh off [--root <workspace-root>]   # disable (kept as .push.sh.off)
bash <skill-dir>/scripts/push.sh strap [--root <workspace-root>] # (re)write the AGENTS.md notice
bash <skill-dir>/scripts/push.sh status                          # what applies here, and why
bash <skill-dir>/scripts/push.sh decide                          # ASK/AUTO/NONE/SKIP/BLOCK + exit code
bash <skill-dir>/scripts/push.sh summary                         # read-only: changes + unpushed commits
bash <skill-dir>/scripts/push.sh push --approved                 # plain git push, never forced
```

## The AGENTS.md notice (sessions without this skill activated)

The signal file is passive: a session that never invokes this skill never sees it. So `on`,
`off` and `strap` maintain a **managed notice block** in `<workspace-root>/AGENTS.md`
(markers `<!-- >>> push signal (managed by push.sh) >>> -->` … `<!-- <<< push signal <<< -->`),
which is always-on context for every future session. The notice states the mechanism, the
current ON/OFF state, and the obligation to run `push.sh decide` at feature completion.

- Idempotent: the block is replaced in place; the rest of AGENTS.md is preserved byte-for-byte.
- `off` keeps the notice with state OFF — the mechanism stays acknowledged even when disabled.
- Never hand-edit inside the markers; the skill rewrites the block. Restrictive rules elsewhere
  in AGENTS.md (or a subfolder's) override the hub signal.

## When you finish implementing a feature

Run `decide` from the repo, then act on the first word it prints:

| verdict | exit | what you do |
| --- | --- | --- |
| `ASK` | 0 | Run `summary`, tell the user what you changed in a sentence or two, and **ask whether to commit and push**. Do nothing until they answer. |
| `AUTO` | 0 | The user set `PUSH_MODE="auto"`: commit, then `push.sh push` (no `--approved` needed). |
| `NONE` | 1 | No signal here. Do not ask and do not push; leave changes uncommitted unless the user asked. |
| `SKIP` | 2 | The signal does not apply: a non-listed branch or a git worktree, i.e. parallel agents. Stay quiet and do not push. |
| `BLOCK` | 3 | Report the reason (detached HEAD, no remote, credentials in the URL). Do not work around it. |

### If the user says yes

1. Stage **only the files for the feature you implemented** — name them; never `git add -A`
   when `summary` shows unrelated or someone else's changes. Leave those alone and say so.
2. Commit with a message in the repo's existing style (check `git log --oneline -10`).
3. Run `push.sh push --approved`. The script refuses `ask` mode without that flag.
4. Report the result and the branch pushed.

If the user says no or "later", leave the changes in place and do not ask again for the same
work. If they want a different branch, a force-push or a rewrite, that is outside this signal
and needs its own explicit approval.

## Defaults and the file

`on` writes this to the workspace; edit it freely (it holds no secrets):

```bash
PUSH_MODE="ask"              # ask | auto
PUSH_BRANCHES="main master"  # the signal applies on these branches only
PUSH_REMOTE="origin"
PUSH_WORKTREES="skip"        # stay quiet in git worktrees (parallel agents)
```

Most solo work happens directly on `main`/`master`, which is why those are the default.
When agents run in parallel they normally use worktrees or feature branches, so the signal goes
quiet there and no agent pushes to `main` behind another's back.

## Rules

- **Turn it on only when asked.** `on` needs a workspace root: if no ancestor has a `.config/`
  the script says so and lists candidates — ask the user which directory is the root and pass
  `--root`; never guess `$HOME`.
- **Never push without the answer** when the verdict is `ASK`. A silent push is the one failure
  this skill exists to prevent.
- **Never force**, delete remote branches or rewrite pushed history under this signal.
- Before the first push of a session, make sure the remote URL `status` shows is the real one.
- If the `repo-sanitize` skill is installed and the diff could contain secrets, scan before
  asking; a finding is a reason to hold the push, and you should tell the user.

# push-skill

Portable [Agent Skills](https://agentskills.io) package with one skill, `push`: a
**workspace signal** that makes an agent ask whether to commit and push after it finishes
implementing a feature.

```bash
bash install.sh                                                # or install a bk-skills bundle
bash ~/.agents/skills/push/scripts/push.sh on --root ~/Workspace   # creates ~/Workspace/.config/.push.sh
bash ~/.agents/skills/push/scripts/push.sh off                     # disable; `on` restores your edits
```

- **The file is the switch.** `<workspace-root>/.config/.push.sh` follows the shared
  skill-config convention (one dot-file per skill in a workspace's `.config/`), found by
  walking up from the current directory. One file covers every repo under the workspace.
- **Ask by default** (`PUSH_MODE="ask"`): the agent shows what changed and asks; it pushes
  only after you say yes. `PUSH_MODE="auto"` commits and pushes without asking.
- **Built for solo work on `main`/`master`.** The signal applies on `PUSH_BRANCHES`
  (default `main master`) and stays quiet in git worktrees and on other branches, where
  parallel agents normally work.
- Never forces a push. Blocks on detached HEAD, a missing remote or credentials in the
  remote URL. Holds no credentials.

The file holds no secrets, so it is safe inside a git tree; ignore `.config/` if you prefer.

Requires Bash 4+, git and the bk-skills shared loader (`~/.config/skill-config/loader.sh`).
Layout: `.agents/skills/push/{SKILL.md,scripts/push.sh}`.

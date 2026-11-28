# auto-push-skill

Provides the `auto-push` Agent Skill. Canonical skill directory:
`.agents/skills/auto-push/`; `install.sh` links it into `~/.claude/skills` and
`~/.qwen/skills`. It is bundled by bk-skills.

## Invariants when editing

- **Default stays OFF.** Never turn the switch on from code paths other than the
  explicit `on` command.
- **Never add force-push, remote-branch deletion or history rewriting** to `autopush.sh`.
- **Never print a remote URL unmasked**; credentials embedded in a URL are a block (exit 2).
- Exit codes are part of the interface: 0 allowed, 1 off, 2 blocked.
- No credentials, tokens or real repo names in `SKILL.md`, README or scripts.

## Validation

`bash -n .agents/skills/auto-push/scripts/autopush.sh`, then exercise on/off/status/check/push
against a throwaway repo with a local bare remote.

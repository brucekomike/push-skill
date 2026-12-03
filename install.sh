#!/usr/bin/env bash
# install.sh — install the git-policy skill for Agent Skills-compatible clients.
#
# Installs to ~/.agents/skills/git-policy and links it from ~/.claude/skills and ~/.qwen/skills.
# It does NOT create the policy file: <workspace-root>/.config/.git-policy.sh only exists
# once you run `policy.sh on` in a workspace.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SRC="${SCRIPT_DIR}/.agents/skills"
DST="${HOME}/.agents/skills"
LINK_ROOTS=("${HOME}/.claude/skills" "${HOME}/.qwen/skills")

[[ -d "$SRC" ]] || { echo "no skills to install in ${SRC}" >&2; exit 1; }

LOADER="${SKILL_CONFIG_LOADER:-${HOME}/.config/skill-config/loader.sh}"
if [[ ! -f "$LOADER" ]]; then
  cat >&2 <<MSG
install.sh: shared config loader not found at ${LOADER}

  Install a bk-skills bundle, which carries the loader and every skill at once:
    gh release download --repo brucekomike/bk-skills --pattern '*.tar.gz'
    bash scripts/install-bundle.sh ./bk-skills-*.tar.gz     # from a bk-skills checkout
    # or: bash scripts/install-bundle.sh --latest

  Nothing was installed. Override the loader location with SKILL_CONFIG_LOADER=...
MSG
  exit 3
fi

mkdir -p "$DST"
for skill in "$SRC"/*/; do
  name="$(basename "$skill")"
  rm -rf "${DST:?}/$name"
  cp -R "$skill" "$DST/$name"
  chmod 755 "$DST/$name/scripts/"*.sh 2>/dev/null || true
  for root in "${LINK_ROOTS[@]}"; do
    mkdir -p "$root"
    rm -rf "${root:?}/$name"
    ln -s "$DST/$name" "$root/$name"
  done
  printf '%-12s %s\n' "$name" "$([[ -f "$DST/$name/SKILL.md" ]] && echo OK || echo MISSING)"
done

echo
echo "To turn the git policy on for a workspace, from inside a repo in it:"
echo "  bash ${DST}/git-policy/scripts/policy.sh on --root <workspace-root>"

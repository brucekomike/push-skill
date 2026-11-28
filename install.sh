#!/usr/bin/env bash
# install.sh — install the push skill for Agent Skills-compatible clients.
#
# Installs to ~/.agents/skills/push and links it from ~/.claude/skills and ~/.qwen/skills.
# It does NOT create the signal: <workspace-root>/.config/.push.sh only exists once you run
# `push.sh on` in a workspace.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SRC="${SCRIPT_DIR}/.agents/skills"
DST="${HOME}/.agents/skills"
LINK_ROOTS=("${HOME}/.claude/skills" "${HOME}/.qwen/skills")

[[ -d "$SRC" ]] || { echo "no skills to install in ${SRC}" >&2; exit 1; }

# The skill resolves the workspace through the shared loader; check first and say how to
# get it — this script never downloads anything itself.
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
  printf '%-10s %s\n' "$name" "$([[ -f "$DST/$name/SKILL.md" ]] && echo OK || echo MISSING)"
done

echo
echo "To turn the signal on for a workspace, from inside a repo in it:"
echo "  bash ${DST}/push/scripts/push.sh on --root <workspace-root>"

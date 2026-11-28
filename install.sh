#!/usr/bin/env bash
# install.sh — install the auto-push skill for Agent Skills-compatible clients.
#
# Installs to ~/.agents/skills/auto-push and links it from ~/.claude/skills and
# ~/.qwen/skills. It sets no switch: auto-push stays OFF until you turn it on in a repo.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SRC="${SCRIPT_DIR}/.agents/skills"
DST="${HOME}/.agents/skills"
LINK_ROOTS=("${HOME}/.claude/skills" "${HOME}/.qwen/skills")

[[ -d "$SRC" ]] || { echo "no skills to install in ${SRC}" >&2; exit 1; }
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
  printf '%-14s %s\n' "$name" "$([[ -f "$DST/$name/SKILL.md" ]] && echo OK || echo MISSING)"
done

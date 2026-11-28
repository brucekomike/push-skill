#!/usr/bin/env bash
# autopush.sh — per-repo switch that says whether an agent may push its own commits.
#
#   autopush.sh status                    show the effective state and why
#   autopush.sh on  [--global] [--allow-protected]
#   autopush.sh off [--global]
#   autopush.sh check                     exit 0 = push allowed now, 1 = switched off, 2 = blocked
#   autopush.sh push                      check, then `git push` (never forced)
#
# The switch is plain git config (bk.autopush), so it lives in .git/config and is
# never committed. Resolution: repo-local value, then --global value, then OFF.
# Run from anywhere inside the repository; use `git -C <dir>` semantics via -C DIR.
set -euo pipefail

DEFAULT_PROTECTED="main master develop trunk production prod release/*"

die() { printf 'autopush: %s\n' "$*" >&2; exit 2; }
say() { printf 'autopush: %s\n' "$*"; }

DIR="."
if [ "${1:-}" = "-C" ]; then DIR="${2:?-C needs a directory}"; shift 2; fi
git -C "$DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not inside a git work tree: $DIR"
g() { git -C "$DIR" "$@"; }

cmd="${1:-status}"; [ $# -gt 0 ] && shift
scope="--local"; allow_protected=0
for a in "$@"; do
  case "$a" in
    --global) scope="--global" ;;
    --allow-protected) allow_protected=1 ;;
    *) die "unknown option: $a" ;;
  esac
done

# value + where it came from
state=off; source_="default (off)"
if v="$(g config --local --get bk.autopush 2>/dev/null)"; then state="$v"; source_="repo (.git/config)"
elif v="$(g config --global --get bk.autopush 2>/dev/null)"; then state="$v"; source_="global (~/.gitconfig)"; fi
case "$state" in true|on|1|yes) state=on ;; *) state=off ;; esac

remote="$(g config --get bk.autopush-remote 2>/dev/null || echo origin)"
branch="$(g symbolic-ref --quiet --short HEAD 2>/dev/null || true)"

# Never echo credentials embedded in a remote URL.
mask_url() { printf '%s' "$1" | sed -E 's#(://)[^/@]*@#\1***@#'; }
url_has_creds() { printf '%s' "$1" | grep -Eq '://[^/@]*:[^/@]*@'; }

is_protected() {
  local b="$1" p list
  list="$DEFAULT_PROTECTED $(g config --get-all bk.autopush-protected 2>/dev/null | tr '\n' ' ')"
  # shellcheck disable=SC2086
  for p in $list; do case "$b" in $p) return 0 ;; esac; done
  return 1
}

protected_ok="$(g config --local --get bk.autopush-allow-protected 2>/dev/null || echo false)"

# prints the reason and returns 0 allowed / 1 off / 2 blocked
evaluate() {
  [ "$state" = on ] || { REASON="auto-push is OFF ($source_) — ask before pushing"; return 1; }
  [ -n "$branch" ] || { REASON="detached HEAD — no branch to push"; return 2; }
  local url
  url="$(g remote get-url "$remote" 2>/dev/null)" || { REASON="remote '$remote' does not exist"; return 2; }
  if url_has_creds "$url"; then REASON="remote '$remote' URL embeds credentials — fix the remote first"; return 2; fi
  if is_protected "$branch" && [ "$protected_ok" != true ]; then
    REASON="'$branch' is a protected branch; enable with: autopush.sh on --allow-protected"; return 2
  fi
  REASON="allowed: push $branch to $remote ($(mask_url "$url"))"; return 0
}

case "$cmd" in
  on)
    g config "$scope" bk.autopush true
    if [ "$allow_protected" = 1 ]; then
      [ "$scope" = "--local" ] || die "--allow-protected is per-repo; drop --global"
      g config --local bk.autopush-allow-protected true
    fi
    say "auto-push ON ($([ "$scope" = --global ] && echo 'all repos without a local value' || echo 'this repo'))"
    ;;
  off)
    g config "$scope" bk.autopush false
    [ "$scope" = "--local" ] && g config --local --unset bk.autopush-allow-protected 2>/dev/null || true
    say "auto-push OFF ($([ "$scope" = --global ] && echo 'global default' || echo 'this repo'))"
    ;;
  status)
    evaluate || true
    printf 'state:     %s  [%s]\n' "$state" "$source_"
    printf 'branch:    %s\n' "${branch:-(detached)}"
    url="$(g remote get-url "$remote" 2>/dev/null || true)"
    printf 'remote:    %s %s\n' "$remote" "$([ -n "$url" ] && mask_url "$url" || echo '(missing)')"
    printf 'protected: %s (branch allowed: %s)\n' "$DEFAULT_PROTECTED" "$protected_ok"
    printf 'verdict:   %s\n' "$REASON"
    ;;
  check)
    rc=0; evaluate || rc=$?
    say "$REASON"; exit "$rc"
    ;;
  push)
    rc=0; evaluate || rc=$?
    say "$REASON"; [ "$rc" = 0 ] || exit "$rc"
    # No force flags are ever passed. -u only when the branch has no upstream yet.
    if g rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
      g push "$remote" "HEAD:refs/heads/$branch"
    else
      g push -u "$remote" "HEAD:refs/heads/$branch"
    fi
    ;;
  -h|--help|help) sed -n '2,13p' "$0" ;;
  *) die "unknown command: $cmd (on|off|status|check|push)" ;;
esac

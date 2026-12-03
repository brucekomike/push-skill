#!/usr/bin/env bash
# push.sh — a workspace-level signal: "after finishing a feature, ask me whether to
# commit and push".
#
#   push.sh on  [--root DIR]     create <workspace-root>/.config/.push.sh (the signal)
#   push.sh off [--root DIR]     disable it (file kept as .push.sh.off, so `on` restores it)
#   push.sh strap [--root DIR]   (re)write the acknowledgment notice in <root>/AGENTS.md
#   push.sh status               what applies to the current directory, and why
#   push.sh decide               one verdict line + exit code, for the agent to act on
#   push.sh summary              read-only: status, diffstat and unpushed commits, to show the user
#   push.sh push [--approved]    plain `git push` of the current branch, never forced
#   (all accept a leading  -C DIR)
#
# on/off also maintain the AGENTS.md notice, so future sessions acknowledge the mechanism
# without activating this skill. The notice is a managed block — do not hand-edit it.
#
# decide exits: 0 ASK or AUTO · 1 NONE (no signal) · 2 SKIP (signal, but not for this
# branch/worktree) · 3 BLOCK (unsafe: detached HEAD, no remote, credentials in the URL).
#
# The signal file is the workspace's own: found by walking up from the current directory
# through the shared skill-config loader, so one file covers every repo beneath it.
set -euo pipefail

LOADER="${SKILL_CONFIG_LOADER:-${HOME}/.config/skill-config/loader.sh}"
BASE=".push.sh"

die() { printf 'push: %s\n' "$1" >&2; exit "${2:-2}"; }
say() { printf 'push: %s\n' "$*"; }

DIR="."; ROOT_OPT=""
while [ $# -gt 0 ]; do
  case "$1" in
    -C) DIR="${2:?-C needs a directory}"; shift 2 ;;
    --root) ROOT_OPT="${2:?--root needs a directory}"; shift 2 ;;
    *) break ;;
  esac
done
cmd="${1:-status}"; [ $# -gt 0 ] && shift
approved=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT_OPT="${2:?--root needs a directory}"; shift ;;
    --approved) approved=1 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done
case "$cmd" in -h|--help|help) sed -n '2,21p' "$0"; exit 0 ;; esac
cd "$DIR" 2>/dev/null || die "no such directory: $DIR"

if [ ! -f "$LOADER" ]; then
  cat >&2 <<EOF
push: shared config loader not found at $LOADER

  Install a bk-skills bundle, which carries the loader and every skill at once:
    gh release download --repo brucekomike/bk-skills --pattern '*.tar.gz'
    bash scripts/install-bundle.sh ./bk-skills-*.tar.gz     # from a bk-skills checkout

  Override the location with SKILL_CONFIG_LOADER=/path/to/loader.sh
EOF
  exit 3
fi
# shellcheck disable=SC1090
source "$LOADER"

# The loader also offers $PWD/config.sh and a global fallback. Neither is a workspace
# signal, and sourcing an unrelated repo's config.sh would be wrong, so only a
# <root>/.config/.push.sh (or an explicit $PUSH_CONFIG) counts.
find_signal() {
  local c; c="$(skillconf_find PUSH 2>/dev/null || true)"
  [ -n "$c" ] || return 1
  if [ "$c" = "${PUSH_CONFIG:-}" ] || [ "$(basename "$c")" = "$BASE" ]; then printf '%s\n' "$c"; return 0; fi
  return 1
}

mask_url() { printf '%s' "$1" | sed -E 's#(://)[^/@]*@#\1***@#'; }
has_creds() { printf '%s' "$1" | grep -Eq '://[^/@]*:[^/@]*@'; }

TEMPLATE='# Push signal for this workspace — its EXISTENCE turns it on.
# Turn it off with `push.sh off` (or delete this file).
#
# After you finish implementing a feature in any repo under this directory, the agent
# asks whether to commit and push it. Nothing is pushed without your answer.

PUSH_MODE="ask"              # ask  = ask before committing and pushing (default)
                             # auto = commit and push without asking
PUSH_BRANCHES="main master"  # the signal applies on these branches only
PUSH_REMOTE="origin"
PUSH_WORKTREES="skip"        # skip = stay quiet inside git worktrees (parallel agents)
'

resolve_root() { # for on/off
  local cfg root top
  if [ -n "$ROOT_OPT" ]; then (cd "$ROOT_OPT" 2>/dev/null && pwd -P) || die "no such directory: $ROOT_OPT"; return; fi
  if cfg="$(find_signal)" && root="$(skillconf_rootof "$cfg")"; then printf '%s\n' "$root"; return; fi
  # nearest ancestor that already has a .config/, but never $HOME itself or /
  local d="$PWD"
  while [ "$d" != "/" ] && [ "$d" != "$HOME" ]; do
    [ -d "$d/.config" ] && { printf '%s\n' "$d"; return; }
    d="$(dirname "$d")"
  done
  top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  { echo "push: cannot tell which directory is the workspace root (no ancestor has a .config/)."
    echo "      Re-run with --root <workspace-root>."
    [ -n "$top" ] && echo "      Candidates: $top (this repo) or $(dirname "$top") (the folder holding it)."
  } >&2
  exit 2
}

STRAP_BEGIN='<!-- >>> push signal (managed by push.sh) >>> -->'
STRAP_END='<!-- <<< push signal <<< -->'

strap_notice() { # $1=root $2=ON|OFF — idempotent managed block in <root>/AGENTS.md
  local root="$1" state="$2" f="$1/AGENTS.md" block b e
  block="$STRAP_BEGIN
## Push signal — acknowledged mechanism

State: **$state** (managed by \`push.sh on|off\`; this block is rewritten by the skill — do not hand-edit).
Signal file: \`$root/.config/.push.sh\`, found by walking up from the working directory;
one file covers every repo beneath it.

After finishing a feature implementation, run the push skill's \`push.sh decide\` in the repo
and act on its verdict: ASK → ask the owner whether to commit and push before ending the turn;
AUTO → the signal's pre-authorized auto mode applies as documented in the skill; NONE → do not
offer pushes; SKIP/BLOCK → do not push, report the reason. \`push.sh summary\` is the read-only
view to show the owner when asking.

The signal is never a blanket approval: no force-push, no credentials in remotes, and a
restrictive AGENTS.md rule in a subfolder overrides the hub signal.
$STRAP_END"
  if [ -f "$f" ] && grep -qF "$STRAP_BEGIN" "$f"; then
    b="$(grep -nF "$STRAP_BEGIN" "$f" | head -1 | cut -d: -f1)"
    e="$(grep -nF "$STRAP_END" "$f" | head -1 | cut -d: -f1)"
    [ -n "$b" ] && [ -n "$e" ] && [ "$e" -ge "$b" ] || die "malformed push notice markers in $f"
    { head -n $((b-1)) "$f"; printf '%s\n' "$block"; tail -n +$((e+1)) "$f"; } > "$f.tmp"
    mv "$f.tmp" "$f"
  else
    [ -f "$f" ] && [ -n "$(tail -c1 "$f")" ] && printf '\n' >> "$f"
    printf '%s\n' "$block" >> "$f"
  fi
  say "notice: $f ($state)"
}

case "$cmd" in
  on)
    root="$(resolve_root)"; f="$root/.config/$BASE"
    mkdir -p "$root/.config"
    if [ -f "$f" ]; then say "already ON: $f"
    elif [ -f "$f.off" ]; then mv "$f.off" "$f"; say "ON (restored your earlier settings): $f"
    else printf '%s' "$TEMPLATE" > "$f"; say "ON: created $f"; fi
    strap_notice "$root" ON
    say "applies to every repo under $root — edit PUSH_MODE / PUSH_BRANCHES there"
    ;;
  off)
    root="$(resolve_root)"; f="$root/.config/$BASE"
    if [ -f "$f" ]; then mv "$f" "$f.off"; say "OFF: moved to $f.off (run \`on\` to restore it)"
    else say "already OFF (no $f)"; fi
    strap_notice "$root" OFF
    ;;
  strap)
    root="$(resolve_root)"
    if find_signal >/dev/null; then strap_notice "$root" ON; else strap_notice "$root" OFF; fi
    ;;
esac
case "$cmd" in on|off|strap) exit 0 ;; esac

# ---- everything below needs a repo + the signal --------------------------------------
PUSH_MODE=ask; PUSH_BRANCHES="main master"; PUSH_REMOTE=origin; PUSH_WORKTREES=skip
VERDICT=NONE; REASON=""; RC=1; CFG=""; BRANCH=""; URL=""

decide() {
  if ! CFG="$(find_signal)"; then
    VERDICT=NONE; RC=1; REASON="no .config/$BASE above $PWD — the push signal is off here"; return
  fi
  # shellcheck disable=SC1090
  source "$CFG"
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || { VERDICT=NONE; RC=1; REASON="signal is on ($CFG) but $PWD is not in a git repo"; return; }
  BRANCH="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  [ -n "$BRANCH" ] || { VERDICT=BLOCK; RC=3; REASON="detached HEAD — no branch to push"; return; }
  if [ "$PUSH_WORKTREES" = skip ] && \
     [ "$(git rev-parse --path-format=absolute --git-dir)" != "$(git rev-parse --path-format=absolute --git-common-dir)" ]; then
    VERDICT=SKIP; RC=2; REASON="this is a git worktree (parallel agent) — the signal is quiet here"; return
  fi
  case " $PUSH_BRANCHES " in *" $BRANCH "*) ;; *)
    VERDICT=SKIP; RC=2; REASON="branch '$BRANCH' is not in PUSH_BRANCHES ($PUSH_BRANCHES) — likely parallel work"; return ;;
  esac
  URL="$(git remote get-url "$PUSH_REMOTE" 2>/dev/null)" \
    || { VERDICT=BLOCK; RC=3; REASON="remote '$PUSH_REMOTE' does not exist"; return; }
  has_creds "$URL" && { VERDICT=BLOCK; RC=3; REASON="remote '$PUSH_REMOTE' URL embeds credentials — fix it first"; return; }
  case "$PUSH_MODE" in
    ask)  VERDICT=ASK;  RC=0; REASON="after finishing a feature, ask the user whether to commit and push $BRANCH to $PUSH_REMOTE ($(mask_url "$URL"))" ;;
    auto) VERDICT=AUTO; RC=0; REASON="commit and push $BRANCH to $PUSH_REMOTE ($(mask_url "$URL")) without asking" ;;
    *)    VERDICT=BLOCK; RC=3; REASON="PUSH_MODE='$PUSH_MODE' is not ask|auto" ;;
  esac
}

decide || true
case "$cmd" in
  decide) say "$VERDICT — $REASON"; exit "$RC" ;;
  status)
    printf 'signal:   %s\n' "${CFG:-none}"
    [ -n "$CFG" ] && printf 'mode:     %s   branches: %s   remote: %s   worktrees: %s\n' "$PUSH_MODE" "$PUSH_BRANCHES" "$PUSH_REMOTE" "$PUSH_WORKTREES"
    printf 'here:     %s  (branch: %s)\n' "$PWD" "${BRANCH:-n/a}"
    printf 'verdict:  %s — %s\n' "$VERDICT" "$REASON"
    ;;
  summary)
    [ "$RC" = 0 ] || { say "$VERDICT — $REASON"; exit "$RC"; }
    echo "== changed files (git status --short)"; git status --short
    echo "== size of change (git diff HEAD --stat)"; git diff HEAD --stat 2>/dev/null | tail -20
    echo "== unpushed commits on $BRANCH"
    git log --oneline "$PUSH_REMOTE/$BRANCH..HEAD" 2>/dev/null || echo "(branch not on $PUSH_REMOTE yet)"
    ;;
  push)
    [ "$RC" = 0 ] || die "$VERDICT — $REASON" "$RC"
    if [ "$VERDICT" = ASK ] && [ "$approved" != 1 ]; then
      die "mode is ask: get the user's yes first, then re-run with --approved" 2
    fi
    say "$VERDICT — pushing $BRANCH to $PUSH_REMOTE ($(mask_url "$URL"))"
    # No force flag is ever passed. -u only when the branch has no upstream yet.
    if git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
      git push "$PUSH_REMOTE" "HEAD:refs/heads/$BRANCH"
    else
      git push -u "$PUSH_REMOTE" "HEAD:refs/heads/$BRANCH"
    fi
    ;;
  *) die "unknown command: $cmd (on|off|strap|status|decide|summary|push)" ;;
esac

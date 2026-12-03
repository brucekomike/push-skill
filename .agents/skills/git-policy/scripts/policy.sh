#!/usr/bin/env bash
# policy.sh — workspace-level git policy for commit, merge, and push.
#
#   policy.sh on  [--root DIR]            create <workspace-root>/.config/.git-policy.sh
#   policy.sh off [--root DIR]            disable it (file kept as .git-policy.sh.off)
#   policy.sh strap [--root DIR]          (re)write the acknowledgment notice in <root>/AGENTS.md
#   policy.sh status                      what applies to the current directory, and why
#   policy.sh decide [commit|merge|push|sanitize]  verdict line + exit code (default: push)
#   policy.sh summary                     read-only: status, diffstat and unpushed commits
#   policy.sh push [--approved]           plain `git push` of the current branch, never forced
#   (all accept a leading  -C DIR)
#
# on/off also maintain the AGENTS.md notice, so future sessions acknowledge the mechanism
# without activating this skill. The notice is a managed block — do not hand-edit it.
#
# decide exits: 0 ASK or AUTO · 1 NONE (no signal) · 2 SKIP (signal, but not for this
# branch/worktree) · 3 BLOCK (unsafe: detached HEAD, no remote, credentials in the URL).
#
# The policy file is the workspace's own: found by walking up from the current directory
# through the shared skill-config loader, so one file covers every repo beneath it.
set -euo pipefail

LOADER="${SKILL_CONFIG_LOADER:-${HOME}/.config/skill-config/loader.sh}"
BASE=".git-policy.sh"
LEGACY_BASE=".push.sh"

die() { printf 'git-policy: %s\n' "$1" >&2; exit "${2:-2}"; }
say() { printf 'git-policy: %s\n' "$*"; }

DIR="."; ROOT_OPT=""
while [ $# -gt 0 ]; do
  case "$1" in
    -C) DIR="${2:?-C needs a directory}"; shift 2 ;;
    --root) ROOT_OPT="${2:?--root needs a directory}"; shift 2 ;;
    *) break ;;
  esac
done
cmd="${1:-status}"; [ $# -gt 0 ] && shift
action=""
approved=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT_OPT="${2:?--root needs a directory}"; shift ;;
    --approved) approved=1 ;;
    commit|merge|push|sanitize)
      [ -z "$action" ] || die "unexpected extra argument: $1"
      action="$1"
      ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done
case "$cmd" in -h|--help|help) sed -n '2,21p' "$0"; exit 0 ;; esac
cd "$DIR" 2>/dev/null || die "no such directory: $DIR"

if [ ! -f "$LOADER" ]; then
  cat >&2 <<EOF
git-policy: shared config loader not found at $LOADER

  Install a bk-skills bundle, which carries the loader and every skill at once:
    gh release download --repo brucekomike/bk-skills --pattern '*.tar.gz'
    bash scripts/install-bundle.sh ./bk-skills-*.tar.gz     # from a bk-skills checkout

  Override the location with SKILL_CONFIG_LOADER=/path/to/loader.sh
EOF
  exit 3
fi
# shellcheck disable=SC1090
source "$LOADER"

# Only <root>/.config/.git-policy.sh (or legacy .config/.push.sh, or explicit env) counts.
find_signal() {
  local c
  c="$(skillconf_find GIT_POLICY 2>/dev/null || true)"
  if [ -n "$c" ] && { [ "$c" = "${GIT_POLICY_CONFIG:-}" ] || [ "$(basename "$c")" = "$BASE" ]; }; then
    printf '%s\n' "$c"; return 0
  fi
  c="$(skillconf_find PUSH 2>/dev/null || true)"
  if [ -n "$c" ] && { [ "$c" = "${PUSH_CONFIG:-}" ] || [ "$(basename "$c")" = "$LEGACY_BASE" ]; }; then
    printf '%s\n' "$c"; return 0
  fi
  return 1
}

mask_url() { printf '%s' "$1" | sed -E 's#(://)[^/@]*@#\1***@#'; }
has_creds() { printf '%s' "$1" | grep -Eq '://[^/@]*:[^/@]*@'; }

TEMPLATE='# Git policy for this workspace — its EXISTENCE turns it on.
# Turn it off with `policy.sh off` (or delete this file).
#
# Controls commit, merge, push, and sanitize behavior across repos under this workspace.
# PUSH_MODE defaults to "ask" — nothing is pushed without your explicit approval.

COMMIT_MODE="ask"              # ask  = ask before committing (default)
                               # auto = commit finished feature changes without asking
MERGE_MODE="ask"               # ask  = ask before merging worker branches (default)
                               # auto = merge verified, conflict-free branches without asking
PUSH_MODE="ask"                # ask  = ask before pushing (default)
                               # auto = push without asking
SANITIZE_MODE="auto"           # auto = run repo-sanitize scan before commit/push (default)
                               # ask  = ask before scanning; skip = do not sanitize
SANITIZE_SKIP_REPOS=""         # space-separated repo names/paths (e.g. private repos) to skip
POLICY_BRANCHES="main master"  # commit/push signal applies on these branches only
POLICY_REMOTE="origin"
POLICY_WORKTREES="skip"        # skip = stay quiet inside git worktrees (parallel agents)
'

resolve_root() { # for on/off/strap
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
  { echo "git-policy: cannot tell which directory is the workspace root (no ancestor has a .config/)."
    echo "            Re-run with --root <workspace-root>."
    [ -n "$top" ] && echo "            Candidates: $top (this repo) or $(dirname "$top") (the folder holding it)."
  } >&2
  exit 2
}

STRAP_BEGIN='<!-- >>> git-policy (managed by policy.sh) >>> -->'
STRAP_END='<!-- <<< git-policy <<< -->'

strap_notice() { # $1=root $2=ON|OFF — idempotent managed block in <root>/AGENTS.md
  local root="$1" state="$2" f="$1/AGENTS.md" block b e
  block="$STRAP_BEGIN
## Git policy — acknowledged mechanism

State: **$state** (managed by \`policy.sh on|off\`; this block is rewritten by the skill — do not hand-edit).
Policy file: \`$root/.config/$BASE\`, found by walking up from the working directory;
one file covers every repo beneath it.

After finishing a feature implementation, run \`policy.sh decide commit\`, \`policy.sh decide sanitize\`,
and \`policy.sh decide push\` in the repo (and \`merge.sh policy\` / \`merge.sh branch\` when merging feature branches):
- \`ASK\` → ask the owner before acting; \`policy.sh summary\` gives the read-only view.
- \`AUTO\` → the policy's pre-authorized auto mode applies as documented in the skill.
- \`NONE\` → no policy active here; leave changes uncommitted and do not offer pushes.
- \`SKIP\`/\`BLOCK\` → do not act, report the reason.

The policy is never a blanket approval: no force-push, no credentials in remotes, and a
restrictive AGENTS.md rule in a subfolder overrides the hub policy.
$STRAP_END"
  if [ -f "$f" ] && grep -qF "$STRAP_BEGIN" "$f"; then
    b="$(grep -nF "$STRAP_BEGIN" "$f" | head -1 | cut -d: -f1)"
    e="$(grep -nF "$STRAP_END" "$f" | head -1 | cut -d: -f1)"
    [ -n "$b" ] && [ -n "$e" ] && [ "$e" -ge "$b" ] || die "malformed git-policy notice markers in $f"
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
    say "applies to every repo under $root — edit COMMIT_MODE / MERGE_MODE / PUSH_MODE there"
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

# ---- everything below needs a repo + the policy --------------------------------------
COMMIT_MODE=ask; MERGE_MODE=ask; PUSH_MODE=ask; SANITIZE_MODE=auto; SANITIZE_SKIP_REPOS=""
POLICY_BRANCHES="main master"; POLICY_REMOTE=origin; POLICY_WORKTREES=skip
VERDICT=NONE; REASON=""; RC=1; CFG=""; BRANCH=""; URL=""

load_policy() {
  if ! CFG="$(find_signal)"; then
    VERDICT=NONE; RC=1; REASON="no .config/$BASE above $PWD — git-policy is off here"
    return 1
  fi
  # shellcheck disable=SC1090
  source "$CFG"
  # Support legacy .push.sh variable names if set.
  POLICY_BRANCHES="${POLICY_BRANCHES:-${PUSH_BRANCHES:-main master}}"
  POLICY_REMOTE="${POLICY_REMOTE:-${PUSH_REMOTE:-origin}}"
  POLICY_WORKTREES="${POLICY_WORKTREES:-${PUSH_WORKTREES:-skip}}"
  COMMIT_MODE="${COMMIT_MODE:-ask}"
  MERGE_MODE="${MERGE_MODE:-${MK_MERGE:-ask}}"
  PUSH_MODE="${PUSH_MODE:-ask}"
  SANITIZE_MODE="${SANITIZE_MODE:-auto}"
  SANITIZE_SKIP_REPOS="${SANITIZE_SKIP_REPOS:-}"
  return 0
}

decide_action() {
  local target="${1:-push}"
  if ! load_policy; then return; fi
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || { VERDICT=NONE; RC=1; REASON="policy is on ($CFG) but $PWD is not in a git repo"; return; }
  BRANCH="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  [ -n "$BRANCH" ] || { VERDICT=BLOCK; RC=3; REASON="detached HEAD — no branch for $target"; return; }

  if [ "$target" = "sanitize" ]; then
    local top repo_name skip_item
    top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    repo_name="$(basename "${top:-$PWD}")"
    for skip_item in $SANITIZE_SKIP_REPOS; do
      if [ "$skip_item" = "$repo_name" ] || [ "$skip_item" = "$top" ]; then
        VERDICT=SKIP; RC=2; REASON="repo '$repo_name' is listed in SANITIZE_SKIP_REPOS — skipping sanitize"; return
      fi
    done
    case "$SANITIZE_MODE" in
      auto) VERDICT=AUTO; RC=0; REASON="run repo-sanitize scan on $repo_name before commit/push" ;;
      ask)  VERDICT=ASK;  RC=0; REASON="ask the user whether to run repo-sanitize scan on $repo_name" ;;
      skip|off) VERDICT=SKIP; RC=2; REASON="SANITIZE_MODE='$SANITIZE_MODE' — skipping sanitize" ;;
      *)    VERDICT=BLOCK; RC=3; REASON="SANITIZE_MODE='$SANITIZE_MODE' is not auto|ask|skip" ;;
    esac
    return
  fi

  if [ "$target" = "merge" ]; then
    case "$MERGE_MODE" in
      ask)  VERDICT=ASK;  RC=0; REASON="ask the user before merging a feature branch into $BRANCH" ;;
      auto) VERDICT=AUTO; RC=0; REASON="merge verified, conflict-free feature branches into $BRANCH without asking" ;;
      *)    VERDICT=BLOCK; RC=3; REASON="MERGE_MODE='$MERGE_MODE' is not ask|auto" ;;
    esac
    return
  fi

  if [ "$POLICY_WORKTREES" = skip ] && \
     [ "$(git rev-parse --path-format=absolute --git-dir)" != "$(git rev-parse --path-format=absolute --git-common-dir)" ]; then
    VERDICT=SKIP; RC=2; REASON="this is a git worktree (parallel agent) — git-policy is quiet here"; return
  fi
  case " $POLICY_BRANCHES " in *" $BRANCH "*) ;; *)
    VERDICT=SKIP; RC=2; REASON="branch '$BRANCH' is not in POLICY_BRANCHES ($POLICY_BRANCHES) — likely parallel work"; return ;;
  esac

  if [ "$target" = "commit" ]; then
    case "$COMMIT_MODE" in
      ask)  VERDICT=ASK;  RC=0; REASON="after finishing a feature, ask the user before committing on $BRANCH" ;;
      auto) VERDICT=AUTO; RC=0; REASON="commit finished feature changes on $BRANCH without asking" ;;
      *)    VERDICT=BLOCK; RC=3; REASON="COMMIT_MODE='$COMMIT_MODE' is not ask|auto" ;;
    esac
    return
  fi

  # target = push
  URL="$(git remote get-url "$POLICY_REMOTE" 2>/dev/null)" \
    || { VERDICT=BLOCK; RC=3; REASON="remote '$POLICY_REMOTE' does not exist"; return; }
  has_creds "$URL" && { VERDICT=BLOCK; RC=3; REASON="remote '$POLICY_REMOTE' URL embeds credentials — fix it first"; return; }
  case "$PUSH_MODE" in
    ask)  VERDICT=ASK;  RC=0; REASON="ask the user before pushing $BRANCH to $POLICY_REMOTE ($(mask_url "$URL"))" ;;
    auto) VERDICT=AUTO; RC=0; REASON="push $BRANCH to $POLICY_REMOTE ($(mask_url "$URL")) without asking" ;;
    *)    VERDICT=BLOCK; RC=3; REASON="PUSH_MODE='$PUSH_MODE' is not ask|auto" ;;
  esac
}

case "$cmd" in
  decide)
    target="${action:-push}"
    decide_action "$target" || true
    say "$VERDICT — $REASON"
    exit "$RC"
    ;;
  status)
    decide_action "push" || true
    printf 'policy:   %s\n' "${CFG:-none}"
    [ -n "$CFG" ] && printf 'modes:    commit=%s  merge=%s  push=%s  sanitize=%s\n' "$COMMIT_MODE" "$MERGE_MODE" "$PUSH_MODE" "$SANITIZE_MODE"
    [ -n "$CFG" ] && printf 'scope:    branches=%s  remote=%s  worktrees=%s\n' "$POLICY_BRANCHES" "$POLICY_REMOTE" "$POLICY_WORKTREES"
    printf 'here:     %s  (branch: %s)\n' "$PWD" "${BRANCH:-n/a}"
    printf 'verdict:  %s — %s\n' "$VERDICT" "$REASON"
    ;;
  summary)
    decide_action "push" || true
    [ "$RC" = 0 ] || { say "$VERDICT — $REASON"; exit "$RC"; }
    echo "== changed files (git status --short)"; git status --short
    echo "== size of change (git diff HEAD --stat)"; git diff HEAD --stat 2>/dev/null | tail -20
    echo "== unpushed commits on $BRANCH"
    git log --oneline "$POLICY_REMOTE/$BRANCH..HEAD" 2>/dev/null || echo "(branch not on $POLICY_REMOTE yet)"
    ;;
  push)
    decide_action "push" || true
    [ "$RC" = 0 ] || die "$VERDICT — $REASON" "$RC"
    if [ "$VERDICT" = ASK ] && [ "$approved" != 1 ]; then
      die "PUSH_MODE is ask: get the user's yes first, then re-run with --approved" 2
    fi
    say "$VERDICT — pushing $BRANCH to $POLICY_REMOTE ($(mask_url "$URL"))"
    # No force flag is ever passed. -u only when the branch has no upstream yet.
    if git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
      git push "$POLICY_REMOTE" "HEAD:refs/heads/$BRANCH"
    else
      git push -u "$POLICY_REMOTE" "HEAD:refs/heads/$BRANCH"
    fi
    ;;
  *) die "unknown command: $cmd (on|off|strap|status|decide|summary|push)" ;;
esac

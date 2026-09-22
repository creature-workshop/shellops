#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/branches.sh" \
  "$SHELLOPS_DIR/lib/git/provenance.sh" \
  "$SHELLOPS_DIR/lib/releases/files.sh"

: <<'FRAGMENT'
What the forge-branch target does (forge-branch.target.op.sh beside this
file): moves a branch on a remote to the commit that earned the rung (ADR
000020). The branch is created when the remote has none, force-moved under a
lease when it does, and left alone when it is already there. Before an
existing branch moves, the provenance rule has to vouch for every commit it
holds and the target does not, a version record the climb rewrote in place
vouched for by the files a release writes (ADR 000034); one it cannot stops
the move, named with its SHA (ADR 000021).
FRAGMENT

__targets__forge_branch__DEFAULT_REMOTE="origin"

: <<'FUN'
Reaches <target>, a forge-branch target, with <commit>: its `.branch` on its
`.remote`, origin when it names none, moved to the commit. Fails when the
target names no branch.

Usage: __targets__forge_branch__reach <target> <commit>
FUN
__targets__forge_branch__reach() {
  __targets__forge_branch__reach__branch="$(@get "$1" '.branch' '')"
  __targets__forge_branch__reach__remote="$(@get "$1" '.remote' "$__targets__forge_branch__DEFAULT_REMOTE")"

  if ! @defined "$__targets__forge_branch__reach__branch"; then
    error "forge-branch: a target names its branch, and this one does not: $1"
    return 1
  fi

  __targets__forge_branch__move "$__targets__forge_branch__reach__remote" "$__targets__forge_branch__reach__branch" "$2"
}

: <<'FUN'
Moves <branch> on <remote> to <target>, a commit this clone holds. Prints
nothing; the log says what moved. Non-zero when the target does not resolve,
a side commit fails provenance, or the push is rejected.

Usage: __targets__forge_branch__move <remote> <branch> <target>
FUN
__targets__forge_branch__move() {
  __targets__forge_branch__move__remote="$1"
  __targets__forge_branch__move__branch="$2"

  if ! __targets__forge_branch__move__target="$(git rev-parse --verify --quiet "${3}^{commit}")"; then
    error "forge-branch: '${3}' is not a commit this clone holds."
    return 1
  fi

  __targets__forge_branch__move__current="$(git__remote_branch_tip "$__targets__forge_branch__move__remote" "$__targets__forge_branch__move__branch")"

  if [ "$__targets__forge_branch__move__current" = "$__targets__forge_branch__move__target" ]; then
    log "${__targets__forge_branch__move__branch} on ${__targets__forge_branch__move__remote} is already at ${__targets__forge_branch__move__target}; nothing to move."
    return 0
  fi

  if @defined "$__targets__forge_branch__move__current"; then
    __targets__forge_branch__refuse_unless_vouched "$__targets__forge_branch__move__remote" "$__targets__forge_branch__move__branch" "$__targets__forge_branch__move__current" "$__targets__forge_branch__move__target" || return 1
  fi

  git__force_move_branch "$__targets__forge_branch__move__remote" "$__targets__forge_branch__move__branch" "$__targets__forge_branch__move__current" "$__targets__forge_branch__move__target" || return 1

  log "Moved ${__targets__forge_branch__move__branch} on ${__targets__forge_branch__move__remote}: ${__targets__forge_branch__move__current:-(none)} -> ${__targets__forge_branch__move__target}."
}

: <<'FUN'
Fails, naming the commit, when a commit <branch> holds at <current> is not
vouched for against <target>; says how many were when every one is.

Usage: __targets__forge_branch__refuse_unless_vouched <remote> <branch> <current> <target>
FUN
__targets__forge_branch__refuse_unless_vouched() {
  __targets__forge_branch__refuse_unless_vouched__masked="$(releases__release_files)" || return 1
  __targets__forge_branch__refuse_unless_vouched__verdict="$(git__provenance "$3" "$4" "$__targets__forge_branch__refuse_unless_vouched__masked")" || return 1

  if @is_true "$(@get "$__targets__forge_branch__refuse_unless_vouched__verdict" '.clean')"; then
    log "${2} on ${1}: $(@get "$__targets__forge_branch__refuse_unless_vouched__verdict" '.commits') side commit(s) vouched for."
    return 0
  fi

  __targets__forge_branch__refuse_unless_vouched__reason="$(@get "$__targets__forge_branch__refuse_unless_vouched__verdict" '.reason')"
  __targets__forge_branch__refuse_unless_vouched__text="$(git__provenance__reason_text "$__targets__forge_branch__refuse_unless_vouched__reason")"
  error "forge-branch: refusing to move ${2} on ${1}: commit $(@get "$__targets__forge_branch__refuse_unless_vouched__verdict" '.commit') has ${__targets__forge_branch__refuse_unless_vouched__text}."
  return 1
}

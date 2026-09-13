#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/branches.sh" \
  "$SHELLOPS_DIR/lib/promotion/provenance.sh"

: <<'DOC'
Moving a rung's branch to the commit that earned the rung (ADR 000020): the
branch is created when the remote has none, force-moved under a lease when it
does, and left alone when it is already there. Before an existing branch
moves, the provenance rule has to vouch for every commit it holds and the
target does not; one it cannot stops the move, named with its SHA (ADR
000021).
DOC

: <<'DOC'
Moves <branch> on <remote> to <target>, a commit this clone holds. Prints
nothing; the log says what moved. Non-zero when the target does not resolve,
a side commit fails provenance, or the push is rejected.

Usage: promotion_move_branch <remote> <branch> <target>
DOC
promotion_move_branch() {
  __promotion_move_branch__remote="$1"
  __promotion_move_branch__branch="$2"

  if ! __promotion_move_branch__target="$(git rev-parse --verify --quiet "${3}^{commit}")"; then
    error "promotion: '${3}' is not a commit this clone holds."
    return 1
  fi

  __promotion_move_branch__current="$(git_remote_branch_tip "$__promotion_move_branch__remote" "$__promotion_move_branch__branch")"

  if [ "$__promotion_move_branch__current" = "$__promotion_move_branch__target" ]; then
    log "${__promotion_move_branch__branch} on ${__promotion_move_branch__remote} is already at ${__promotion_move_branch__target}; nothing to move."
    return 0
  fi

  if @defined "$__promotion_move_branch__current"; then
    __promotion_move__refuse_unless_vouched "$__promotion_move_branch__remote" "$__promotion_move_branch__branch" "$__promotion_move_branch__current" "$__promotion_move_branch__target" || return 1
  fi

  git_force_move_branch "$__promotion_move_branch__remote" "$__promotion_move_branch__branch" "$__promotion_move_branch__current" "$__promotion_move_branch__target" || return 1

  log "Moved ${__promotion_move_branch__branch} on ${__promotion_move_branch__remote}: ${__promotion_move_branch__current:-(none)} -> ${__promotion_move_branch__target}."
}

: <<'DOC'
Fails, naming the commit, when a commit <branch> holds at <current> is not
vouched for against <target>; says how many were when every one is.

Usage: __promotion_move__refuse_unless_vouched <remote> <branch> <current> <target>
DOC
__promotion_move__refuse_unless_vouched() {
  __promotion_move__refuse_unless_vouched__verdict="$(promotion_provenance "$3" "$4")" || return 1

  if @is_true "$(@get "$__promotion_move__refuse_unless_vouched__verdict" '.clean')"; then
    log "${2} on ${1}: $(@get "$__promotion_move__refuse_unless_vouched__verdict" '.commits') side commit(s) vouched for."
    return 0
  fi

  error "promotion: refusing to move ${2} on ${1}: commit $(@get "$__promotion_move__refuse_unless_vouched__verdict" '.commit') has $(@get "$__promotion_move__refuse_unless_vouched__verdict" '.reason')."
  return 1
}

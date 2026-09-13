#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/branches.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/promotion/ladder.sh" \
  "$SHELLOPS_DIR/lib/promotion/provenance.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'DOC'
Moving a rung's branches to the commit that earned the rung (ADR 000020): a
branch is created when the remote has none, force-moved under a lease when it
does, and left alone when it is already there. Before an existing branch
moves, the provenance rule has to vouch for every commit it holds and the
target does not; one it cannot stops the move, named with its SHA (ADR
000021). A tag's rung on the ladder the manifest names says which branches
move at a site.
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

: <<'DOC'
Moves every branch at <site> that the tag recording <version> earns on the
ladder the manifest names, on <remote>, origin when omitted, in the order the
ladder gives; a refused move stops the ones after it. Non-zero when no tag
records the version, the version sits on no rung of the ladder, or a move
fails.

Usage: promotion_move_rung_branches <site> <version> [<remote>]
DOC
promotion_move_rung_branches() {
  __promotion_move_rung_branches__site="$1"
  __promotion_move_rung_branches__remote="${3:-origin}"

  __promotion_move_rung_branches__tag="$(tag_for_version "$2")"
  if ! @defined "$__promotion_move_rung_branches__tag"; then
    error "promotion: no tag records ${2}."
    return 1
  fi
  __promotion_move_rung_branches__target="$(git rev-parse --verify --quiet "${__promotion_move_rung_branches__tag}^{commit}")" || return 1

  __promotion_move_rung_branches__ladder="$(manifest_get ladder)" || return 1
  __promotion_move_rung_branches__rung="$(ladder_rung_of_version "$__promotion_move_rung_branches__ladder" "$2")" || return 1
  __promotion_move_rung_branches__branches="$(ladder_branches "$__promotion_move_rung_branches__ladder" "$__promotion_move_rung_branches__site" "$__promotion_move_rung_branches__rung")" || return 1

  if [ "$(@len "$__promotion_move_rung_branches__branches")" -eq 0 ]; then
    log "A ${__promotion_move_rung_branches__rung} tag moves no branch at ${__promotion_move_rung_branches__site}."
    return 0
  fi

  log "A ${__promotion_move_rung_branches__rung} tag moves $(@join "$__promotion_move_rung_branches__branches" ", ") at ${__promotion_move_rung_branches__site} to ${__promotion_move_rung_branches__target}."
  __promotion_move_rung_branches__refused="$(@any __promotion_move__branch_refused "$__promotion_move_rung_branches__branches" "$__promotion_move_rung_branches__remote" "$__promotion_move_rung_branches__target")"
  @is_false "$__promotion_move_rung_branches__refused"
}

: <<'DOC'
@any predicate: moves the wrapped branch <element> on <remote> to <target>,
and succeeds when the move was refused, so the walk stops at the first
refusal and no later branch moves past it.

  $1 element   $2 remote   $3 target
DOC
__promotion_move__branch_refused() {
  ! promotion_move_branch "$2" "$(@unwrap "$1")" "$3"
}

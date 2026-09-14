#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/branches.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/promotion/api.sh" \
  "$SHELLOPS_DIR/lib/rungs/provenance.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'DOC'
Moving a rung's branches to the commit that earned the rung (ADR 000020): a
branch is created when the remote has none, force-moved under a lease when it
does, and left alone when it is already there. Before an existing branch
moves, the provenance rule has to vouch for every commit it holds and the
target does not; one it cannot stops the move, named with its SHA (ADR
000021). What a tag's rung points to on the ladder the manifest names says
which branches move at a site.
DOC

: <<'DOC'
Moves <branch> on <remote> to <target>, a commit this clone holds. Prints
nothing; the log says what moved. Non-zero when the target does not resolve,
a side commit fails provenance, or the push is rejected.

Usage: rungs_move_branch <remote> <branch> <target>
DOC
rungs_move_branch() {
  __rungs_move_branch__remote="$1"
  __rungs_move_branch__branch="$2"

  if ! __rungs_move_branch__target="$(git rev-parse --verify --quiet "${3}^{commit}")"; then
    error "promotion: '${3}' is not a commit this clone holds."
    return 1
  fi

  __rungs_move_branch__current="$(git_remote_branch_tip "$__rungs_move_branch__remote" "$__rungs_move_branch__branch")"

  if [ "$__rungs_move_branch__current" = "$__rungs_move_branch__target" ]; then
    log "${__rungs_move_branch__branch} on ${__rungs_move_branch__remote} is already at ${__rungs_move_branch__target}; nothing to move."
    return 0
  fi

  if @defined "$__rungs_move_branch__current"; then
    __rungs_move__refuse_unless_vouched "$__rungs_move_branch__remote" "$__rungs_move_branch__branch" "$__rungs_move_branch__current" "$__rungs_move_branch__target" || return 1
  fi

  git_force_move_branch "$__rungs_move_branch__remote" "$__rungs_move_branch__branch" "$__rungs_move_branch__current" "$__rungs_move_branch__target" || return 1

  log "Moved ${__rungs_move_branch__branch} on ${__rungs_move_branch__remote}: ${__rungs_move_branch__current:-(none)} -> ${__rungs_move_branch__target}."
}

: <<'DOC'
Fails, naming the commit, when a commit <branch> holds at <current> is not
vouched for against <target>; says how many were when every one is.

Usage: __rungs_move__refuse_unless_vouched <remote> <branch> <current> <target>
DOC
__rungs_move__refuse_unless_vouched() {
  __rungs_move__refuse_unless_vouched__verdict="$(rungs_provenance "$3" "$4")" || return 1

  if @is_true "$(@get "$__rungs_move__refuse_unless_vouched__verdict" '.clean')"; then
    log "${2} on ${1}: $(@get "$__rungs_move__refuse_unless_vouched__verdict" '.commits') side commit(s) vouched for."
    return 0
  fi

  error "promotion: refusing to move ${2} on ${1}: commit $(@get "$__rungs_move__refuse_unless_vouched__verdict" '.commit') has $(@get "$__rungs_move__refuse_unless_vouched__verdict" '.reason')."
  return 1
}

: <<'DOC'
Moves every branch at <site> that the tag recording <version> points to on
the ladder the manifest names, on <remote>, origin when omitted, in the order
the ladder gives; a refused move stops the ones after it. Non-zero when no
tag records the version, the ladder does not climb the version's rung, or a
move fails.

Usage: rungs_move_branches <site> <version> [<remote>]
DOC
rungs_move_branches() {
  __rungs_move_branches__site="$1"
  __rungs_move_branches__remote="${3:-origin}"

  __rungs_move_branches__tag="$(tag_for_version "$2")"
  if ! @defined "$__rungs_move_branches__tag"; then
    error "promotion: no tag records ${2}."
    return 1
  fi
  __rungs_move_branches__target="$(git rev-parse --verify --quiet "${__rungs_move_branches__tag}^{commit}")" || return 1

  __rungs_move_branches__ladder="$(manifest_get promotion)" || return 1
  __rungs_move_branches__rung="$(promotion_rung_of_version "$2")" || return 1
  __rungs_move_branches__branches="$(__rungs_move__branches_at "$__rungs_move_branches__ladder" "$__rungs_move_branches__rung" "$__rungs_move_branches__site")" || return 1

  if [ "$(@len "$__rungs_move_branches__branches")" -eq 0 ]; then
    log "A ${__rungs_move_branches__rung} tag moves no branch at ${__rungs_move_branches__site}."
    return 0
  fi

  log "A ${__rungs_move_branches__rung} tag moves $(@join "$__rungs_move_branches__branches" ", ") at ${__rungs_move_branches__site} to ${__rungs_move_branches__target}."
  __rungs_move_branches__refused="$(@any __rungs_move__branch_refused "$__rungs_move_branches__branches" "$__rungs_move_branches__remote" "$__rungs_move_branches__target")"
  @is_false "$__rungs_move_branches__refused"
}

: <<'DOC'
Prints the branches at <site> that a tag at <rung> moves on the ladder
<name>, in the order they move: the target there read as a branch list,
which is what a target is on a ladder of forges; empty when the rung points
at nothing there. Fails when the ladder does not climb the rung.

  __rungs_move__branches_at default rc internal  ->  ["staging", "preview"]

Usage: __rungs_move__branches_at <name> <rung> <site>
DOC
__rungs_move__branches_at() {
  __rungs_move__branches_at__target="$(promotion_target "$1" "$2" "$3")" || return 1

  if @defined "$__rungs_move__branches_at__target"; then
    printf '%s\n' "$__rungs_move__branches_at__target"
  else
    @arr
  fi
}

: <<'DOC'
@any predicate: moves the wrapped branch <element> on <remote> to <target>,
and succeeds when the move was refused, so the walk stops at the first
refusal and no later branch moves past it.

  $1 element   $2 remote   $3 target
DOC
__rungs_move__branch_refused() {
  ! rungs_move_branch "$2" "$(@unwrap "$1")" "$3"
}

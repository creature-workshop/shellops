#!/bin/sh

import "$SHELLOPS_DIR/lib/git/commits.sh"

: <<'DOC'
The provenance rule of the promotion path (ADR 000021): a rung's branch may be
force-moved to a commit only when every commit the branch holds and the target
does not is a cherry-pick of one the target already carries, so the move loses
no work. A commit is vouched for by the trailer `cherry-pick -x` writes,
naming a source that is an ancestor of the target, or failing a trailer, by
carrying the same patch as a commit the target has and the branch does not.
DOC

__promotion_provenance__NO_TRAILER="no cherry-pick trailer, and no commit on the target carries the same patch"
__promotion_provenance__NOT_ANCESTOR="the cherry-pick source is not an ancestor of the target"

: <<'DOC'
Judges whether <branch> may be force-moved to <target> without losing work.
Prints a struct: clean with the number of side commits vouched for, or the
first commit that is not and why.

  promotion_provenance released main  ->  {"clean": true, "commits": 1}
  promotion_provenance released main  ->  {"clean": false, "commit": "3f1c...", "reason": "..."}

Usage: promotion_provenance <branch> <target>
DOC
promotion_provenance() {
  __promotion_provenance__branch="$1"
  __promotion_provenance__target="$2"

  __promotion_provenance__commits="$(git_side_commits "$__promotion_provenance__branch" "$__promotion_provenance__target")" || return 1
  __promotion_provenance__patches="$(git_patch_ids "$__promotion_provenance__target" "^$__promotion_provenance__branch")" || return 1

  __promotion_provenance__offender="$(@find __promotion_provenance__offends "$__promotion_provenance__commits" "$__promotion_provenance__target" "$__promotion_provenance__patches")"
  if [ "$__promotion_provenance__offender" = "$(@null)" ]; then
    @obj '.clean' true '.commits' "$(@len "$__promotion_provenance__commits")"
    return 0
  fi

  __promotion_provenance__sha="$(@unwrap "$__promotion_provenance__offender")"
  @obj \
    '.clean' false \
    '.commit' "$__promotion_provenance__sha" \
    '.reason' "$(__promotion_provenance__reason "$__promotion_provenance__sha" "$__promotion_provenance__target" "$__promotion_provenance__patches")"
}

: <<'DOC'
@find predicate: succeeds when the side commit $1 (wrapped) fails provenance
against target $2, given the target's patch ids $3.
DOC
__promotion_provenance__offends() {
  @defined "$(__promotion_provenance__reason "$(@unwrap "$1")" "$2" "$3")"
}

: <<'DOC'
Prints why side commit $1 fails provenance against target $2, given the
target's patch ids $3; nothing when it passes. A trailer naming an ancestor
of the target passes; a trailer naming anything else fails; no trailer
passes only when the target carries the same patch.
DOC
__promotion_provenance__reason() {
  __promotion_provenance__reason__source="$(git_cherry_pick_source "$1")"

  if @defined "$__promotion_provenance__reason__source"; then
    if @is_true "$(git_is_ancestor "$__promotion_provenance__reason__source" "$2")"; then
      return 0
    fi
    printf '%s\n' "$__promotion_provenance__NOT_ANCESTOR"
    return 0
  fi

  if @is_true "$(__promotion_provenance__patch_on_target "$1" "$3")"; then
    return 0
  fi
  printf '%s\n' "$__promotion_provenance__NO_TRAILER"
}

: <<'DOC'
Prints true when the patch of commit $1 is among the target's patch ids $2.
DOC
__promotion_provenance__patch_on_target() {
  @any __promotion_provenance__patch_id_eq "$2" "$(git_patch_id "$1")"
}

: <<'DOC'
@any predicate: succeeds when the patch id element $1 (wrapped) equals $2.
DOC
__promotion_provenance__patch_id_eq() {
  [ "$(@unwrap "$1")" = "$2" ]
}

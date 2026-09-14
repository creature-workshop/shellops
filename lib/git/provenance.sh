#!/bin/sh

import "$SHELLOPS_DIR/lib/git/commits.sh"

: <<'DOC'
Whether a branch can be replaced by a commit without losing work: every
commit the branch holds and the commit does not has to be vouched for, by the
trailer `cherry-pick -x` writes naming a source the commit descends from, or
failing a trailer, by carrying the same patch as a commit the target has and
the branch does not. A forced branch move reads this verdict before it runs
(ADR 000021).
DOC

__git_provenance__NO_TRAILER="no cherry-pick trailer, and no commit on the target carries the same patch"
__git_provenance__NOT_ANCESTOR="the cherry-pick source is not an ancestor of the target"

: <<'DOC'
Judges whether <branch> may be force-moved to <target> without losing work.
Prints a struct: clean with the number of side commits vouched for, or the
first commit that is not and why.

  git_provenance released main  ->  {"clean": true, "commits": 1}
  git_provenance released main  ->  {"clean": false, "commit": "3f1c...", "reason": "..."}

Usage: git_provenance <branch> <target>
DOC
git_provenance() {
  __git_provenance__branch="$1"
  __git_provenance__target="$2"

  __git_provenance__commits="$(git_side_commits "$__git_provenance__branch" "$__git_provenance__target")" || return 1
  __git_provenance__patches="$(git_patch_ids "$__git_provenance__target" "^$__git_provenance__branch")" || return 1

  __git_provenance__offender="$(@find __git_provenance__offends "$__git_provenance__commits" "$__git_provenance__target" "$__git_provenance__patches")"
  if [ "$__git_provenance__offender" = "$(@null)" ]; then
    @obj '.clean' true '.commits' "$(@len "$__git_provenance__commits")"
    return 0
  fi

  __git_provenance__sha="$(@unwrap "$__git_provenance__offender")"
  @obj \
    '.clean' false \
    '.commit' "$__git_provenance__sha" \
    '.reason' "$(__git_provenance__reason "$__git_provenance__sha" "$__git_provenance__target" "$__git_provenance__patches")"
}

: <<'DOC'
@find predicate: succeeds when the side commit $1 (wrapped) fails provenance
against target $2, given the target's patch ids $3.
DOC
__git_provenance__offends() {
  @defined "$(__git_provenance__reason "$(@unwrap "$1")" "$2" "$3")"
}

: <<'DOC'
Prints why side commit $1 fails provenance against target $2, given the
target's patch ids $3; nothing when it passes. A trailer naming an ancestor
of the target passes; a trailer naming anything else fails; no trailer
passes only when the target carries the same patch.
DOC
__git_provenance__reason() {
  __git_provenance__reason__source="$(git_cherry_pick_source "$1")"

  if @defined "$__git_provenance__reason__source"; then
    if @is_true "$(git_is_ancestor "$__git_provenance__reason__source" "$2")"; then
      return 0
    fi
    printf '%s\n' "$__git_provenance__NOT_ANCESTOR"
    return 0
  fi

  if @is_true "$(__git_provenance__patch_on_target "$1" "$3")"; then
    return 0
  fi
  printf '%s\n' "$__git_provenance__NO_TRAILER"
}

: <<'DOC'
Prints true when the patch of commit $1 is among the target's patch ids $2.
DOC
__git_provenance__patch_on_target() {
  @any __git_provenance__patch_id_eq "$2" "$(git_patch_id "$1")"
}

: <<'DOC'
@any predicate: succeeds when the patch id element $1 (wrapped) equals $2.
DOC
__git_provenance__patch_id_eq() {
  [ "$(@unwrap "$1")" = "$2" ]
}

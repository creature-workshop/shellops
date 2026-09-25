#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/git/commits.sh"

: <<'MODULE'
Replaying a branch's commits onto another commit, and asking whether they go
cleanly, in a clone that keeps the branch, index and working tree it had.

The scheduler's tick asks both of one merge request: whether its head rebases
onto the trunk at all, which decides whether it stays in the landing queue,
and what commit the head becomes, which is what the tick pushes. Both are the
same replay, so both run it, in a scratch worktree the caller never sees.

The replay signs nothing. It is the author's commits being moved, not the
tick's, so a tick needs no signing key and two ticks replaying the same head
onto the same commit write the same commit.

The git module reads the repository from PROJ.
MODULE

: <<'PUB_FUN'
Prints the commit <head> becomes when its commits since it forked from <onto>
are replayed onto <onto>; <onto>'s own commit when <head> holds nothing it
does not. Non-zero, printing nothing, when a commit conflicts.

  git__rebase__onto feat/lower 7d681d79  ->  9a02f1c3...

args:
  $1  The head to replay, a commit or a branch
  $2  The commit to replay it onto
PUB_FUN
git__rebase__onto() {
  __git__rebase__onto__scratch="$(mktemp -d)" || return 1
  __git__rebase__onto__status=0
  __git__rebase__onto__commit="$(__git__rebase__replay "$1" "$2" "$__git__rebase__onto__scratch/tree")" \
    || __git__rebase__onto__status=$?
  git__worktree_remove "$__git__rebase__onto__scratch/tree"
  rm -rf "$__git__rebase__onto__scratch"

  if [ "$__git__rebase__onto__status" -ne 0 ]; then
    return "$__git__rebase__onto__status"
  fi
  printf '%s\n' "$__git__rebase__onto__commit"
}

: <<'PUB_FUN'
Prints true when <head> replays onto <onto> with no conflict, false when a
commit conflicts. Non-zero when either resolves to no commit, so a head the
clone has not fetched never reads as a conflict.

  git__rebase__clean feat/lower origin/main  ->  true

args:
  $1  The head to replay, a commit or a branch
  $2  The commit to replay it onto
PUB_FUN
git__rebase__clean() {
  git__commit_of "$1" > /dev/null || return 1
  git__commit_of "$2" > /dev/null || return 1

  __git__rebase__clean__status=0
  git__rebase__onto "$1" "$2" > /dev/null || __git__rebase__clean__status=$?

  @succeeds [ "$__git__rebase__clean__status" -eq 0 ]
}

: <<'FUN'
Prints the commit <head> becomes when replayed onto <onto>, in a detached
worktree at <dir>: the fork point is where the two last met, and the commits
above it are replayed there. Leaves the worktree behind for the caller to
remove, and abandons a replay that conflicts so the worktree can go. Non-zero
when a commit conflicts or git refuses.
FUN
__git__rebase__replay() {
  git__worktree_checkout "$3" "$1" || return 1
  __git__rebase__replay__fork="$(git__commits__fork_point "$1" "$2")" || return 1

  if ! git -C "$3" -c commit.gpgSign=false rebase --onto "$2" "$__git__rebase__replay__fork" HEAD > /dev/null 2>&1; then
    git -C "$3" rebase --abort > /dev/null 2>&1
    return 1
  fi

  git -C "$3" rev-parse HEAD
}

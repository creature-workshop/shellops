#!/bin/sh

import "$SHELLOPS_DIR/lib/git/api.sh"

: <<'DOC'
Reading commits as git relates them: which ones a branch holds beyond
another, whether one descends from another, the identity of the change one
carries, and the source a `cherry-pick -x` recorded in its message.
DOC

: <<'DOC'
Prints the commits reachable from <branch> and not from <target>, oldest
first, as a struct array of SHAs; the empty array when the target holds
everything the branch does.

  git_side_commits released main  ->  ["3f1c...", "9a02..."]

Usage: git_side_commits <branch> <target>
DOC
git_side_commits() {
  __git_side_commits__listed="$(git -C "$(__git_api__repo)" rev-list --reverse "$1" "^$2")" || return 1
  if ! @defined "$__git_side_commits__listed"; then
    @arr
    return 0
  fi

  @split "$__git_side_commits__listed"
}

: <<'DOC'
Prints the commit that <sha>'s cherry-pick trailer names, the line
`cherry-pick -x` appends to a message; nothing when the message carries none.

Usage: git_cherry_pick_source <sha>
DOC
git_cherry_pick_source() {
  git -C "$(__git_api__repo)" log -1 --format=%B "$1" \
    | awk -f "$SHELLOPS_DIR/lib/git/cherry_pick_source.awk"
}

: <<'DOC'
Prints true when <ancestor> is reachable from <descendant>, false otherwise.

Usage: git_is_ancestor <ancestor> <descendant>
DOC
git_is_ancestor() {
  @succeeds git -C "$(__git_api__repo)" merge-base --is-ancestor "$1" "$2"
}

: <<'DOC'
Prints the stable patch id of one commit: the identity of its change, which
survives a rebase or a cherry-pick that resolved cleanly.

Usage: git_patch_id <sha>
DOC
git_patch_id() {
  git -C "$(__git_api__repo)" diff-tree -p "$1" \
    | git -C "$(__git_api__repo)" patch-id --stable \
    | cut -d' ' -f1
}

: <<'DOC'
Prints the stable patch ids of every non-merge commit in a revision range, as
a struct array; the empty array for an empty range.

  git_patch_ids main ^released  ->  ["e1b6...", "77a0..."]

Usage: git_patch_ids <rev-list arguments...>
DOC
git_patch_ids() {
  __git_patch_ids__listed="$(git -C "$(__git_api__repo)" log -p --no-merges "$@" \
    | git -C "$(__git_api__repo)" patch-id --stable \
    | cut -d' ' -f1)" || return 1
  if ! @defined "$__git_patch_ids__listed"; then
    @arr
    return 0
  fi

  @split "$__git_patch_ids__listed"
}

# lib/git/commits.sh (fragment)

Reading commits as git relates them: which ones a branch holds beyond
another, whether one descends from another, the identity of the change one
carries, and the source a `cherry-pick -x` recorded in its message.

## Public functions

### `git_side_commits`

Prints the commits reachable from <branch> and not from <target>, oldest
first, as a struct array of SHAs; the empty array when the target holds
everything the branch does.

  git_side_commits released main  ->  ["3f1c...", "9a02..."]

Usage: git_side_commits <branch> <target>

### `git_cherry_pick_source`

Prints the commit that <sha>'s cherry-pick trailer names, the line
`cherry-pick -x` appends to a message; nothing when the message carries none.

Usage: git_cherry_pick_source <sha>

### `git_is_ancestor`

Prints true when <ancestor> is reachable from <descendant>, false otherwise.

Usage: git_is_ancestor <ancestor> <descendant>

### `git_patch_id`

Prints the stable patch id of one commit: the identity of its change, which
survives a rebase or a cherry-pick that resolved cleanly.

Usage: git_patch_id <sha>

### `git_patch_ids`

Prints the stable patch ids of every non-merge commit in a revision range, as
a struct array; the empty array for an empty range.

  git_patch_ids main ^released  ->  ["e1b6...", "77a0..."]

Usage: git_patch_ids <rev-list arguments...>

## Private functions



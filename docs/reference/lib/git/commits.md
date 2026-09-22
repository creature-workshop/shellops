# lib/git/commits.sh (module)

Reading commits as git relates them: which ones a branch holds beyond
another, whether one descends from another, the identity of the change one
carries, and the source a `cherry-pick -x` recorded in its message.

## Public functions

### `git__side_commits`

Prints the commits reachable from <branch> and not from <target>, oldest
first, as a struct array of SHAs; the empty array when the target holds
everything the branch does.

  git__side_commits released main  ->  ["3f1c...", "9a02..."]

Usage: git__side_commits <branch> <target>

### `git__cherry_pick_source`

Prints the commit that <sha>'s cherry-pick trailer names, the line
`cherry-pick -x` appends to a message; nothing when the message carries none.

Usage: git__cherry_pick_source <sha>

### `git__is_ancestor`

Prints true when <ancestor> is reachable from <descendant>, false otherwise.

Usage: git__is_ancestor <ancestor> <descendant>

### `git__patch_id`

Prints the stable patch id of one commit: the identity of its change, which
survives a rebase or a cherry-pick that resolved cleanly.

Usage: git__patch_id <sha>

### `git__patch_ids`

Prints the stable patch ids of every non-merge commit in a revision range, as
a struct array; the empty array for an empty range.

  git__patch_ids main ^released  ->  ["e1b6...", "77a0..."]

Usage: git__patch_ids <rev-list arguments...>

### `git__commits__parent_of`

Prints the first parent of <sha>; nothing for a root commit, which has none.
Non-zero when <sha> resolves to no commit.

  git__commits__parent_of 9a02...  ->  3f1c...

Usage: git__commits__parent_of <sha>

### `git__commits__with_parent`

Prints the commits in a revision range whose first parent is <parent>, as a
struct array of SHAs; the empty array when none is. A version record a climb
rewrote in place is found on the line this way: its twin shares its parent.

  git__commits__with_parent 3f1c... main ^released  ->  ["9a02..."]

Usage: git__commits__with_parent <parent> <rev-list arguments...>

### `git__commits__amend`

Rewrites the commit at HEAD in place: the same parent, the message <message>,
and exactly <paths> as the working tree holds them, whatever else the index
or the tree carries. Non-zero when git refuses.

Usage: git__commits__amend "chore: release 1.2.0-rc.1" '["manifest.json"]'

### `git__commits__trailer`

Prints the value of the trailer <token> in <sha>'s message, the last one when
the message carries several; nothing when it carries none. Non-zero when
<sha> resolves to no commit.

  git__commits__trailer 9a02... Release-Record  ->  1.2.0-rc.1

Usage: git__commits__trailer <sha> <token>

## Private functions



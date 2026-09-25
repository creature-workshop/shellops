# lib/git/tags.sh (module)

Tags as refs: which ones the repository holds, which sit on a commit, whether
a branch reaches one, and dropping one here and on a remote.

## Public functions

### `git__tags`

Prints every tag the repository holds, as a struct array of names; the empty
array when it holds none.

  git__tags  ->  ["1.2.0-dev.9", "1.2.0-rc.1", "nightly"]

Usage: git__tags

### `git__tags_at`

Prints the tags pointing at the commit <ref> names, as a struct array; the
empty array when none does. Non-zero when <ref> resolves to no commit.

  git__tags_at HEAD  ->  ["1.2.0-dev.9", "v1.2.0-dev.9"]

Usage: git__tags_at <ref>

### `git__branches_containing`

Prints the branches, local and remote-tracking, whose history holds the
commit <ref> names, as a struct array; the empty array when none does.
Non-zero when <ref> resolves to no commit.

The listing is read whole rather than piped into a reader that stops at the
first line: a reader closing the pipe early hands git a broken pipe, which
under pipefail reads as no branch at all.

  git__branches_containing 1.2.0-dev.9  ->  ["main", "origin/main"]

Usage: git__branches_containing <ref>

### `git__tag_reached`

Prints true when some branch, local or remote-tracking, reaches the commit
<tag> points at, and false when none does. Non-zero when <tag> points at no
commit.

  git__tag_reached 1.2.0-dev.9  ->  true    (on the trunk)
  git__tag_reached 1.2.0-rc.1   ->  false   (on a record off it)

Usage: git__tag_reached <tag>

### `git__tag_delete`

Deletes <tag> from this clone. A tag the clone does not hold is nothing to do
and succeeds.

Usage: git__tag_delete <tag>

### `git__tag_delete_remote`

Deletes <tag> on <remote>. Non-zero when the remote refuses.

Usage: git__tag_delete_remote <remote> <tag>

## Private functions



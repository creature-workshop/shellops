#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
The on-disk git shapes a test needs standing up before it can assert anything.

A fixture is domain knowledge -- what a repository looks like on disk, and what
has to be there alongside it for a case to mean something -- so it belongs to
the module that owns the domain rather than to whichever suite needed it first.
It sits beside api.sh instead of inside it so importing the git module does not
hand production code a set of fixtures.

Nothing here knows what runs it: paths are given, not read out of a harness
variable.
FRAGMENT

: <<'PUB_FUN'
Builds a repository at <dir> holding one commit, and tags that commit with
every name that follows, in the order given. Prints <dir>.

The names are taken as written, so a case about tag prefixes gives the tags
the form it means to test.

Usage: git__fixture_tagged_repo "$BATS_TEST_TMPDIR/repo" v3.0.0-dev.33 v3.0.0-dev.34
PUB_FUN
git__fixture_tagged_repo() {
  __git__fixture_tagged_repo__dir="$1"
  shift

  git init -q -b main "$__git__fixture_tagged_repo__dir"
  git -C "$__git__fixture_tagged_repo__dir" config user.name test
  git -C "$__git__fixture_tagged_repo__dir" config user.email test@example.com
  git -C "$__git__fixture_tagged_repo__dir" config commit.gpgSign false
  git -C "$__git__fixture_tagged_repo__dir" config tag.gpgSign false
  git -C "$__git__fixture_tagged_repo__dir" commit -q --allow-empty -m seed

  # A signing configuration around the test would turn these into annotated
  # tags, which need a message; a release tag is a plain ref pointing at a
  # commit, and that is what the guard is given to read.
  for __git__fixture_tagged_repo__tag in "$@"; do
    git -C "$__git__fixture_tagged_repo__dir" \
      -c tag.gpgSign=false \
      tag "$__git__fixture_tagged_repo__tag"
  done

  printf '%s\n' "$__git__fixture_tagged_repo__dir"
}

#!/usr/bin/env bats
# The git fixture contract: the shapes lib/git/fixtures.sh stands up for a
# suite, here the branch published from a clone's working tree onto the bare
# remote it was cloned from.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/api.sh"
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"

  FORGE="$(git__fixture_bare_remote "$BATS_TEST_TMPDIR/forge.git")"
  CLONE="$(git__fixture_clone "$FORGE" "$BATS_TEST_TMPDIR/clone")"
}

@test "orphan_branch: the remote gains the branch as one parentless commit holding the working tree's files, and the clone sits on it" {
  mkdir -p "$CLONE/d"
  printf 'a\n' > "$CLONE/a.txt"
  printf 'b\n' > "$CLONE/d/b.txt"

  commit="$(git__fixture_orphan_branch "$CLONE" store)"

  assert_equal "$(git -C "$FORGE" rev-parse store)" "$commit"
  assert_equal "$(git -C "$FORGE" rev-list --count store)" 1
  files="$(GIT_REPO="$FORGE" git__files_at store)"
  @get at1 "$files" '.[0]'
  assert_equal "$at1" a.txt
  @get at2 "$files" '.[1]'
  assert_equal "$at2" d/b.txt
  @get at3 "$files" '.[2]'
  assert_equal "$at3" null
  assert_equal "$(git -C "$CLONE" symbolic-ref --short HEAD)" store
}

@test "orphan_branch: a working tree with no file publishes a branch holding none" {
  git__fixture_orphan_branch "$CLONE" empty >/dev/null

  @arr at4
  assert_equal "$(GIT_REPO="$FORGE" git__files_at empty)" "$at4"
}

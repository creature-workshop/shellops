#!/usr/bin/env bats
# Covers lib/releases/orphans.sh: a tag no branch reaches is an orphan unless
# its commit is a record, since a release above dev sits on a record off the
# trunk that its tag alone reaches (ADR 000044).

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/orphans.sh"
  import "$SHELLOPS_DIR/lib/releases/fixtures.sh"

  REPO="$BATS_TEST_TMPDIR/repo"
  releases__fixture_attempt_repo "$REPO" 1.2.0-dev.9 1.2.0-alpha.1 1.2.0-rc.1 1.2.0 >/dev/null
  export PROJ="$REPO"
  export GIT_REPO="$REPO"
}

# Leaves a tag on a commit no branch reaches and no record trailer marks.
tag_dropped_commit() {
  git -C "$REPO" checkout -q --detach main
  git -C "$REPO" -c user.name=t -c user.email=t@t -c commit.gpgSign=false commit -q --allow-empty -m dropped
  git -C "$REPO" -c tag.gpgSign=false tag "$1"
  git -C "$REPO" checkout -q main
}

@test "releases__tag_is_orphan: a tag the trunk reaches is no orphan" {
  assert_equal "$(releases__tag_is_orphan 1.2.0-dev.9)" false
}

@test "releases__tag_is_orphan: a record off the trunk is no orphan, at any tier" {
  assert_equal "$(releases__tag_is_orphan 1.2.0-alpha.1)" false
  assert_equal "$(releases__tag_is_orphan 1.2.0-rc.1)" false
  assert_equal "$(releases__tag_is_orphan 1.2.0)" false
}

@test "releases__tag_is_orphan: a tag on a dropped commit that records nothing is an orphan, version-shaped or not" {
  tag_dropped_commit stray
  tag_dropped_commit 1.2.0-beta.1

  assert_equal "$(releases__tag_is_orphan stray)" true
  assert_equal "$(releases__tag_is_orphan 1.2.0-beta.1)" true
}

@test "releases__tag_is_orphan: a name that is no tag answers false" {
  assert_equal "$(releases__tag_is_orphan nothing)" false
}

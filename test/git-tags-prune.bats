#!/usr/bin/env bats
# actions/git/tags/prune -- which tags are orphans.
#
# A release above dev is recorded on a commit off the trunk that its tag
# alone reaches (ADR 000044), so reachability from a branch cannot be what
# tells an orphan: a record is kept, and a tag on a commit a force-push left
# behind is pruned.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/fixtures.sh"

  REPO_DIR="$BATS_TEST_TMPDIR/repo"
  releases__fixture_attempt_repo "$REPO_DIR" 1.2.0-dev.9 1.2.0-alpha.1 1.2.0-rc.1 1.2.0 >/dev/null
}

# Runs the action inside the fixture repository, dry, where its git calls
# read the tags the case set up.
run_prune() {
  run env -C "$REPO_DIR" PROJ="$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/tags/prune" --dry-run
}

# Leaves a tag on a commit no branch reaches and no record trailer marks: the
# shape a force-push leaves behind.
leave_orphan() {
  git -C "$REPO_DIR" checkout -q -b scratch
  git -C "$REPO_DIR" -c user.name=t -c user.email=t@t -c commit.gpgSign=false commit -q --allow-empty -m "dropped"
  git -C "$REPO_DIR" -c tag.gpgSign=false tag "$1"
  git -C "$REPO_DIR" checkout -q main
  git -C "$REPO_DIR" branch -q -D scratch
}

@test "prune: a record off the trunk is not an orphan, so an attempt's tags all stay" {
  run_prune
  assert_success
  assert_output --partial "No orphaned tags found."
}

@test "prune: a tag on a commit no branch reaches and no record marks is an orphan" {
  leave_orphan stray

  run_prune
  assert_success
  assert_output --partial "Would prune: stray"
  assert_output --partial "Would prune 1 orphaned tag(s)."
  refute_output --partial "1.2.0-rc.1"
  refute_output --partial "1.2.0-alpha.1"
}

@test "prune: a version tag a force-push orphaned is still pruned, since it records nothing" {
  leave_orphan 1.2.0-beta.1

  run_prune
  assert_success
  assert_output --partial "Would prune: 1.2.0-beta.1"
  refute_output --partial "1.2.0-rc.1"
}

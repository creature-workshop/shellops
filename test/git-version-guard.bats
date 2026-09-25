#!/usr/bin/env bats

# actions/git/version-guard -- whether a tag may be cut as the next release.
#
# The guard judges versions, not names, so a repository that writes its tags
# v-prefixed and plans them bare is still held to advancing past its tip.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  import "$SHELLOPS_DIR/lib/releases/fixtures.sh"

  REPO_DIR="$BATS_TEST_TMPDIR/repo"
}

# Runs the guard inside the fixture repository, where its git calls read the
# tags the case set up.
run_guard() {
  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/version-guard" "$@"
}

@test "version-guard: refuses a bare version behind a v-prefixed tip" {
  git__fixture_tagged_repo "$REPO_DIR" v3.0.0-dev.34 >/dev/null

  run_guard 3.0.0-dev.33
  assert_failure
  assert_output --partial "3.0.0-dev.33"
  assert_output --partial "3.0.0-dev.34"
}

@test "version-guard: refuses the tip's own version under the other prefix" {
  git__fixture_tagged_repo "$REPO_DIR" v3.0.0-dev.34 >/dev/null

  run_guard 3.0.0-dev.34
  assert_failure
  assert_output --partial "does not advance"
}

@test "version-guard: allows a version that advances past a v-prefixed tip" {
  git__fixture_tagged_repo "$REPO_DIR" v3.0.0-dev.34 >/dev/null

  run_guard 3.0.0-dev.35
  assert_success
}

@test "version-guard: allows a v-prefixed tag that advances past a bare tip" {
  git__fixture_tagged_repo "$REPO_DIR" 3.0.0-dev.34 >/dev/null

  run_guard v3.0.0-dev.35
  assert_success
}

@test "version-guard: allows any version in a repository with no tags" {
  git__fixture_tagged_repo "$REPO_DIR" >/dev/null

  run_guard 0.1.0
  assert_success
}

@test "version-guard: refuses a tag whose name is already taken" {
  git__fixture_tagged_repo "$REPO_DIR" v3.0.0-dev.34 >/dev/null

  run_guard v3.0.0-dev.34
  assert_failure
  assert_output --partial "already exists"
}

@test "version-guard: refuses a tag that carries no version" {
  git__fixture_tagged_repo "$REPO_DIR" v3.0.0-dev.34 >/dev/null

  run_guard nightly
  assert_failure
  assert_output --partial "not a version"
}

@test "version-guard: refuses to judge with no tag given" {
  git__fixture_tagged_repo "$REPO_DIR" >/dev/null

  run_guard
  assert_failure
  assert_output --partial "usage"
}

@test "version-guard: refuses a dev of a version whose stable is recorded off the trunk" {
  releases__fixture_attempt_repo "$REPO_DIR" 1.2.0-dev.9 1.2.0-rc.1 1.2.0 >/dev/null

  run_guard 1.2.0-dev.10
  assert_failure
  assert_output --partial "does not advance past the latest release 1.2.0"
}

@test "version-guard: allows the next version after a stable recorded off the trunk" {
  releases__fixture_attempt_repo "$REPO_DIR" 1.2.0-dev.9 1.2.0-rc.1 1.2.0 >/dev/null

  run_guard 1.2.1-dev.1
  assert_success
}

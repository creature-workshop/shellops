#!/usr/bin/env bats
# The cargo fixture contract: the crate repository and crate-file shapes
# lib/cargo/fixtures.sh stands up for a suite.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/cargo/fixtures.sh"

  TEST_TMPDIR="$(mktemp -d)"
  export PROJ="$TEST_TMPDIR"
}

teardown() {
  rm -rf "$TEST_TMPDIR"
}

@test "crate_repo: seeds a crate at the root and pushes it" {
  repo="$(cargo_fixture_crate_repo "$TEST_TMPDIR")"
  work="$(@get "$repo" '.work')"
  origin="$(@get "$repo" '.origin')"

  assert_equal "$(cat "$work/Cargo.toml")" 'version = "1.2.3"'
  assert_equal "$(cat "$work/Cargo.lock")" 'version = "1.2.3"'
  assert_equal "$(git -C "$work" status --porcelain)" ''
  assert_equal "$(git -C "$origin" log -1 --format=%s main)" 'seed'
}

@test "crate_repo: a nested crate keeps the root's own pair" {
  repo="$(cargo_fixture_crate_repo "$TEST_TMPDIR" engine)"
  work="$(@get "$repo" '.work')"

  assert_equal "$(cat "$work/engine/Cargo.toml")" 'version = "1.2.3"'
  assert_equal "$(cat "$work/engine/Cargo.lock")" 'version = "1.2.3"'
  assert [ -f "$work/Cargo.toml" ]
  assert [ -f "$work/Cargo.lock" ]
}

@test "crate_files: the version is the caller's to pick" {
  cargo_fixture_crate_files "$TEST_TMPDIR/crate" 2.0.0-rc.1

  assert_equal "$(cat "$TEST_TMPDIR/crate/Cargo.toml")" 'version = "2.0.0-rc.1"'
  assert_equal "$(cat "$TEST_TMPDIR/crate/Cargo.lock")" 'version = "2.0.0-rc.1"'
}

@test "write_version: writes the manifest the way the cargo writer would" {
  cargo_fixture_write_version 2.1.0 "$TEST_TMPDIR/Cargo.toml"

  assert_equal "$(cat "$TEST_TMPDIR/Cargo.toml")" 'version = "2.1.0"'
}

@test "lock_beside: the lockfile lands beside the manifest it locks" {
  mkdir -p "$TEST_TMPDIR/engine"
  cargo_fixture_lock_beside "$TEST_TMPDIR/engine/Cargo.toml"

  assert_equal "$(cat "$TEST_TMPDIR/engine/Cargo.lock")" 'locked'
}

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
  repo="$(cargo__fixture_crate_repo "$TEST_TMPDIR")"
  work="$(@get "$repo" '.work')"
  origin="$(@get "$repo" '.origin')"

  assert_equal "$(cat "$work/Cargo.toml")" 'version = "1.2.3"'
  assert_equal "$(cat "$work/Cargo.lock")" 'version = "1.2.3"'
  assert_equal "$(git -C "$work" status --porcelain)" ''
  assert_equal "$(git -C "$origin" log -1 --format=%s main)" 'seed'
}

@test "crate_repo: a nested crate keeps the root's own pair" {
  repo="$(cargo__fixture_crate_repo "$TEST_TMPDIR" engine)"
  work="$(@get "$repo" '.work')"

  assert_equal "$(cat "$work/engine/Cargo.toml")" 'version = "1.2.3"'
  assert_equal "$(cat "$work/engine/Cargo.lock")" 'version = "1.2.3"'
  assert [ -f "$work/Cargo.toml" ]
  assert [ -f "$work/Cargo.lock" ]
}

@test "crate_files: the version is the caller's to pick" {
  cargo__fixture_crate_files "$TEST_TMPDIR/crate" 2.0.0-rc.1

  assert_equal "$(cat "$TEST_TMPDIR/crate/Cargo.toml")" 'version = "2.0.0-rc.1"'
  assert_equal "$(cat "$TEST_TMPDIR/crate/Cargo.lock")" 'version = "2.0.0-rc.1"'
}

@test "write_version: writes the manifest the way the cargo writer would" {
  cargo__fixture_write_version 2.1.0 "$TEST_TMPDIR/Cargo.toml"

  assert_equal "$(cat "$TEST_TMPDIR/Cargo.toml")" 'version = "2.1.0"'
}

@test "lock_beside: the lockfile lands beside the manifest it locks" {
  mkdir -p "$TEST_TMPDIR/engine"
  cargo__fixture_lock_beside "$TEST_TMPDIR/engine/Cargo.toml"

  assert_equal "$(cat "$TEST_TMPDIR/engine/Cargo.lock")" 'locked'
}

@test "workspace: the root lists its members and declares each by path" {
  cargo__fixture_workspace "$TEST_TMPDIR/ws" a b

  run cat "$TEST_TMPDIR/ws/Cargo.toml"
  assert_line --index 0 '[workspace]'
  assert_line --index 1 'members = ["a", "b"]'
  assert_line --index 2 '[workspace.dependencies]'
  assert_line --index 3 'a = { path = "a" }'
  assert_line --index 4 'b = { path = "b" }'
}

@test "dependencies: a table of the given lines lands under the package" {
  cargo__fixture_package "$TEST_TMPDIR/b" b
  cargo__fixture_dependencies "$TEST_TMPDIR/b" dev-dependencies 'a = { path = "../a" }'

  run cat "$TEST_TMPDIR/b/Cargo.toml"
  assert_line --index 0 '[package]'
  assert_line --index 4 '[dev-dependencies]'
  assert_line --index 5 'a = { path = "../a" }'
}

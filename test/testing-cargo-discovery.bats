#!/usr/bin/env bats

# Cargo's "native" discovery (lib/testing/frameworks/cargo/cargo.runner.op.sh):
# given areas' paths, find the Rust sources that belong to some cargo package.
# cargo_discover_all answers every area in one call; cargo_discover is the
# same rule for a single area. A package is a tracked Cargo.toml declaring a
# [package] name, and it owns every file beneath its directory.

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/cargo/fixtures.sh"

  setup_proj

  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

make_crate() {
  cargo__fixture_package "$TEST_PROJ/$1" "$2"
}

@test "discover_all: finds each area's package-owned Rust sources" {
  make_crate "crates/foo" "foo"
  make_crate "vendor/bar" "bar"

  run cargo_discover_all "native" '{"a":["crates"],"b":["vendor"]}' '["*.rs"]' '[]'
  assert_success
  assert_struct '{"a":["crates/foo/src/lib.rs"],"b":["vendor/bar/src/lib.rs"]}'
}

@test "discover_all: drops files that belong to no cargo package" {
  make_crate "crates/foo" "foo"
  make_file "docs/notes.rs"

  run cargo_discover_all "native" '{"a":["crates"],"b":["docs"]}' '["*.rs"]' '[]'
  assert_success
  assert_equal "$(jq -c '.a' <<< "$output")" '["crates/foo/src/lib.rs"]'
  assert_equal "$(jq -c '.b' <<< "$output")" '[]'
}

@test "discover_all: a crate with its own [workspace] still owns its files" {
  make_crate "engine/lowering/fuzz" "lowering-fuzz"

  run cargo_discover_all "native" '{"engine":["engine"]}' '["*.rs"]' '[]'
  assert_success
  assert_equal "$(jq -c '.engine' <<< "$output")" '["engine/lowering/fuzz/src/lib.rs"]'
}

@test "discover_all: a package at the repo root owns files anywhere in the repo" {
  cargo__fixture_package "$TEST_PROJ" "root-crate"

  run cargo_discover_all "native" '{"src":["src"]}' '["*.rs"]' '[]'
  assert_success
  assert_equal "$(jq -c '.src' <<< "$output")" '["src/lib.rs"]'
}

@test "discover_all: returns {} for any strategy other than native" {
  make_crate "crates/foo" "foo"

  run cargo_discover_all "filename" '{"a":["crates"]}' '["*.rs"]' '[]'
  assert_success
  assert_struct '{}'
}

@test "discover_all: ignores a Cargo.toml git does not track" {
  setup_git_proj
  make_crate "crates/foo" "foo"
  make_crate "crates/bar" "bar"
  # bar's sources are tracked but its manifest is not: without a tracked
  # [package] above them, they resolve to no package.
  track_files crates/foo crates/bar/src

  run cargo_discover_all "native" '{"a":["crates"]}' '["*.rs"]' '[]'
  assert_success
  assert_equal "$(jq -c '.a' <<< "$output")" '["crates/foo/src/lib.rs"]'
}

@test "discover: finds the area's package-owned Rust sources" {
  make_crate "crates/foo" "foo"
  make_crate "crates/bar" "bar"

  run cargo_discover "native" '["crates"]' '["*.rs"]' '[]'
  assert_success
  assert_struct '["crates/bar/src/lib.rs","crates/foo/src/lib.rs"]'
}

@test "discover: drops files that belong to no cargo package" {
  make_crate "crates/foo" "foo"
  make_file "docs/notes.rs"

  run cargo_discover "native" '["crates","docs"]' '["*.rs"]' '[]'
  assert_success
  assert_struct '["crates/foo/src/lib.rs"]'
}

@test "discover: applies the exclude patterns" {
  make_crate "crates/foo" "foo"
  make_file "crates/foo/src/generated.rs"

  run cargo_discover "native" '["crates"]' '["*.rs"]' '["generated.rs"]'
  assert_success
  assert_struct '["crates/foo/src/lib.rs"]'
}

@test "discover: returns [] for any strategy other than native" {
  make_crate "crates/foo" "foo"

  # "filename" is resolver-owned and cargo does not opt into it, so cargo_discover
  # contributes nothing for it.
  run cargo_discover "filename" '["crates"]' '["*.rs"]' '[]'
  assert_success
  assert_struct '[]'
}

@test "attach_tests: attaches native-discovered files to the area's cargo suite" {
  make_crate "crates/foo" "foo"

  local suites='{"cargo":{"runner":"cargo","glob":"*.rs","discovery":["native"]}}'

  run testing__attach_tests '{"rust":{"paths":["crates"]}}' "$suites"
  assert_success
  assert_equal "$(jq -c '.rust.tests.cargo' <<< "$output")" '["crates/foo/src/lib.rs"]'
}

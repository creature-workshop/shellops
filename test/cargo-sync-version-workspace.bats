#!/usr/bin/env bats
# The --workspace grammar: a bare flag means true, an explicit true/false is
# consumed, and any other token is handed back to the parser.
# shellcheck disable=SC2317,SC2030,SC2031,SC2034

setup() {
  load helpers/cargo_sync_version.bash
  cargo_sync_version_setup
}

@test "bare --workspace writes the workspace package" {
  run main --workspace 1.2.3

  assert_success
  assert_equal "$(cat "$WROTE")" "workspace version=1.2.3 path="
}

@test "--workspace true writes the workspace package" {
  run main --workspace true 1.2.3

  assert_success
  assert_equal "$(cat "$WROTE")" "workspace version=1.2.3 path="
}

@test "--workspace false writes the crate package" {
  run main --workspace false --crate demo 1.2.3

  assert_success
  assert_equal "$(cat "$WROTE")" "crate version=1.2.3 path="
}

@test "--workspace as the last argument still means true" {
  run main 1.2.3 --workspace

  assert_success
  assert_equal "$(cat "$WROTE")" "workspace version=1.2.3 path="
}

@test "--workspace with nothing else is still a missing version" {
  run main --workspace

  assert_failure
  assert_output --partial "version not supplied"
}

@test "bare --workspace hands the flag after it back to the parser" {
  # Verbatim the argv `action release` builds for its own bump.
  run main --workspace --cargo-path engine/Cargo.toml 1.2.3

  assert_success
  assert_equal "$(cat "$WROTE")" "workspace version=1.2.3 path=engine/Cargo.toml"
}

@test "--workspace true consumes its value before the flag after it" {
  run main --workspace true --cargo-path engine/Cargo.toml 1.2.3

  assert_success
  assert_equal "$(cat "$WROTE")" "workspace version=1.2.3 path=engine/Cargo.toml"
}

@test "bare --workspace hands --push back to the parser" {
  forbid_writes
  ARG_BRANCH=""

  run main 1.2.3 --workspace --push

  assert_failure
  assert_output --partial "no branch to push to"
}

@test "a non-boolean after --workspace is read as the version" {
  run main --workspace maybe

  assert_failure
  assert_output --partial "Invalid semver: maybe"
}

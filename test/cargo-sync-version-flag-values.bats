#!/usr/bin/env bats
# A value-taking flag standing last in argv reports itself against the usage.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/cargo_sync_version.bash
  cargo_sync_version_setup
}

@test "a trailing --cargo-path reports itself" {
  run main --cargo-path

  assert_failure
  assert_output --partial "--cargo-path requires a value"
}

@test "a trailing --crate reports itself" {
  run main --crate

  assert_failure
  assert_output --partial "--crate requires a value"
}

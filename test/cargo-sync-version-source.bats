#!/usr/bin/env bats
# The version-source rules of `action cargo sync-version`: exactly one of a
# positional semver or --from-manifest, and nothing else.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/cargo_sync_version.bash
  cargo_sync_version_setup
}

@test "a missing version is an error" {
  run main

  assert_failure
  assert_output --partial "version not supplied"
}

@test "--from-manifest and a positional version are exclusive" {
  run main --from-manifest 1.2.3

  assert_failure
  assert_output --partial "mutually exclusive"
}

@test "an unknown flag is rejected" {
  run main --nope 1.2.3

  assert_failure
  assert_output --partial "Unknown option: --nope"
}

@test "--help prints the usage and exits 0" {
  run main --help

  assert_success
  assert_output --partial "action cargo sync-version"
}

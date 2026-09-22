#!/usr/bin/env bats
# Reading the version from manifest.json .latest: an empty value is a clean
# no-op, an unreadable one is an error.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/cargo_sync_version.bash
  cargo_sync_version_setup
}

@test "an empty latest writes nothing" {
  manifest__get() { echo ""; }
  forbid_writes

  run main --from-manifest

  assert_success
  assert_output --partial "nothing to sync"
}

@test "--from-manifest writes the recorded version" {
  manifest__get() { echo "1.3.0"; }

  run main --from-manifest --workspace true

  assert_success
  assert_equal "$(cat "$WROTE")" "workspace version=1.3.0 path="
}

@test "a missing latest read is an error" {
  manifest__get() { return 1; }

  run main --from-manifest

  assert_failure
  assert_output --partial "could not read .latest"
}

#!/usr/bin/env bats
# Covers `action release`: which arm each subcommand takes, the arguments
# prepare refuses, and the bare form publishing only once a release was cut.
# The work itself is lib/releases/prepare.sh, covered by
# test/releases.prepare.bats. The action is sourced; its case "$0" guard keeps
# main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"
  release_prepare() { echo prepare >> "$CALLS"; }
  release_publish() { echo publish >> "$CALLS"; }
  release_prepared() { @false; }
}

@test "prepare: hands off to release_prepare and nothing else" {
  run main prepare
  assert_success
  assert_equal "$(cat "$CALLS")" "prepare"
}

@test "prepare: takes no options but help" {
  run main prepare --nope
  assert_failure
  assert_output --partial "Unknown option: --nope"
  assert_equal "$(cat "$CALLS")" ""

  run main prepare --help
  assert_success
  assert_output --partial "Usage: action release"
}

@test "publish: hands off to release_publish alone" {
  run main publish
  assert_success
  assert_equal "$(cat "$CALLS")" "publish"
}

@test "bare: prepares, and publishes only once a release was cut" {
  run main
  assert_success
  assert_equal "$(cat "$CALLS")" "prepare"

  : > "$CALLS"
  release_prepared() { @true; }
  run main
  assert_success
  assert_equal "$(cat "$CALLS")" "prepare
publish"
}

@test "an unknown subcommand is refused with the usage" {
  run main frobnicate
  assert_failure
  assert_output --partial "Unknown subcommand: frobnicate"
  assert_output --partial "Usage: action release"
  assert_equal "$(cat "$CALLS")" ""
}

@test "--help prints the usage" {
  run main --help
  assert_success
  assert_output --partial "Usage: action release"
}

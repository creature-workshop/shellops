#!/usr/bin/env bats
# Covers `action release hop`: the argument it checks and the version it hands
# to lib/releases/hop.sh, whose behaviour test/releases.hop.bats covers. The
# action is sourced; its case "$0" guard keeps main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  HOPS="$BATS_TEST_TMPDIR/hops"
  : > "$HOPS"
  releases__release_hop() { printf '%s\n' "$*" >> "$HOPS"; }
}

@test "hop: hands the version to the release hop" {
  run main hop 1.2.0-beta.1
  assert_success
  assert_equal "$(cat "$HOPS")" "1.2.0-beta.1"
}

@test "hop: the version is the one argument" {
  run main hop
  assert_failure
  assert_output --partial "expected <version>, got 0 argument(s)"
  assert_equal "$(cat "$HOPS")" ""
}

@test "hop: --help prints the usage" {
  run main hop --help
  assert_success
  assert_output --partial "action release hop <version>"
}

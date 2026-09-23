#!/usr/bin/env bats
# Covers `action release promote`: the argument it checks and the version it
# hands to lib/releases/reach.sh, whose behaviour test/releases.reach.bats
# covers. The action is sourced; its case "$0" guard keeps main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  WALKS="$BATS_TEST_TMPDIR/walks"
  : > "$WALKS"
  releases__release_promote() { printf '%s\n' "$*" >> "$WALKS"; }
}

@test "promote: hands the version to the release promotion" {
  run main promote 1.2.0-beta.1
  assert_success
  assert_equal "$(cat "$WALKS")" "1.2.0-beta.1"
}

@test "promote: the version is the one argument" {
  run main promote
  assert_failure
  assert_output --partial "expected <version>, got 0 argument(s)"
  assert_equal "$(cat "$WALKS")" ""
}

@test "promote: --help prints the usage" {
  run main promote --help
  assert_success
  assert_output --partial "action release promote <version>"
}

#!/usr/bin/env bats
# Covers `action release move-branches`: the arguments it checks and the walk
# it hands to lib/promotion/move.sh, whose behaviour test/promotion.move.bats
# covers. The action is sourced; its case "$0" guard keeps main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  WALKS="$BATS_TEST_TMPDIR/walks"
  : > "$WALKS"
  promotion_move_rung_branches() { printf '%s\n' "$*" >> "$WALKS"; }
}

@test "move-branches: hands the site and version to the rung walk" {
  run main move-branches internal 1.2.0
  assert_success
  assert_equal "$(cat "$WALKS")" "internal 1.2.0"
}

@test "move-branches: the site and the version are the two arguments" {
  run main move-branches 1.2.0
  assert_failure
  assert_output --partial "expected <site> <version>, got 1 argument(s)"
  assert_equal "$(cat "$WALKS")" ""
}

@test "move-branches: --help prints the usage" {
  run main move-branches --help
  assert_success
  assert_output --partial "action release move-branches <site> <version>"
}

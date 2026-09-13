#!/usr/bin/env bats
# Covers `action release move-branch`: the arguments it checks and the move it
# hands to lib/promotion/move.sh, whose behaviour test/promotion.move.bats
# covers. The action is sourced; its case "$0" guard keeps main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  MOVES="$BATS_TEST_TMPDIR/moves"
  : > "$MOVES"
  promotion_move_branch() { printf '%s %s %s\n' "$1" "$2" "$3" >> "$MOVES"; }
}

@test "move-branch: hands the remote, branch and target to the promotion move" {
  run main move-branch origin released abc123
  assert_success
  assert_equal "$(cat "$MOVES")" "origin released abc123"
}

@test "move-branch: fewer than three arguments is a usage error" {
  run main move-branch origin released
  assert_failure
  assert_output --partial "expected <remote> <branch> <target>, got 2 argument(s)"
  assert_equal "$(cat "$MOVES")" ""
}

@test "move-branch: --help prints the usage" {
  run main move-branch --help
  assert_success
  assert_output --partial "action release move-branch <remote> <branch> <target>"
}

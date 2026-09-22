#!/usr/bin/env bats
# Covers `action release move-branch`: the arguments it checks and the
# forge-branch target it hands to the target kind, whose behaviour
# test/targets.forge-branch.bats covers. The action is sourced; its case "$0"
# guard keeps main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  MOVES="$BATS_TEST_TMPDIR/moves"
  : > "$MOVES"
  targets__reach() { printf '%s %s %s %s\n' "$(@get "$1" '.kind')" "$(@get "$1" '.remote')" "$(@get "$1" '.branch')" "$2" >> "$MOVES"; }
}

@test "move-branch: hands a forge-branch target on the remote, and the commit, to the target kind" {
  run main move-branch origin released abc123
  assert_success
  assert_equal "$(cat "$MOVES")" "forge-branch origin released abc123"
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

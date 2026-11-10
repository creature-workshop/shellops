#!/usr/bin/env bats
# Covers `action release move-branch`: the arguments it checks and the branch
# site in the worktree repository on the remote it puts the commit at, whose
# behaviour test/sites.branch.bats covers. The action is sourced; its case "$0"
# guard keeps main from running.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/actions/release"

  MOVES="$BATS_TEST_TMPDIR/moves"
  : > "$MOVES"
  sites__put() { @get __setup__get_1 "$2" '.kind'; @get __setup__get_2 "$2" '.repository.remote'; @get __setup__get_3 "$2" '.branch'; @get __setup__get_4 "$3" '.commit'; printf '%s %s %s %s\n' "$__setup__get_1" "$__setup__get_2" "$__setup__get_3" "$__setup__get_4" >> "$MOVES"; }
}

@test "move-branch: puts the commit at the branch site in the worktree repository on the remote" {
  run main move-branch origin released abc123
  assert_success
  assert_equal "$(cat "$MOVES")" "branch origin released abc123"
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

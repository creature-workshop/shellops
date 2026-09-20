#!/usr/bin/env bats
# shellcheck disable=SC2034  # globals here configure the sourced code under test

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/likec4/api.sh"
  source "$SHELLOPS_DIR/lib/likec4/fixtures.sh"
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ"
  BARE_PATH="$PATH"
  PATH="$(likec4__fixture_cli "$BATS_TEST_TMPDIR/bin"):$PATH"
}

@test "likec4__export_figures: exports a figure view to a PNG named for the view without its prefix" {
  __project="$(likec4__fixture_project "$PROJ/adrs/0003-a-decision/figures" figures)"

  run likec4__export_figures "$__project"
  assert_success
  assert [ -f "$__project/1a.png" ]
  assert [ ! -f "$__project/f1a.png" ]
}

@test "likec4__export_figures: leaves a view without the prefix unexported" {
  __project="$(likec4__fixture_project "$PROJ/figures" figures)"

  run likec4__export_figures "$__project"
  assert_success
  assert [ ! -f "$__project/scratch.png" ]
}

@test "likec4__export_figures: exports the views the given prefix names" {
  __project="$(likec4__fixture_project "$PROJ/figures" figures)"

  run likec4__export_figures "$__project" scr
  assert_success
  assert [ -f "$__project/atch.png" ]
  assert [ ! -f "$__project/1a.png" ]
}

@test "likec4__export_figures: fails, naming the project, when its sources do not parse" {
  __project="$(likec4__fixture_project "$PROJ/figures" figures)"
  : > "$__project/broken.c4"

  run likec4__export_figures "$__project"
  assert_failure
  assert_output --partial "the LikeC4 sources in $__project are invalid"
}

@test "likec4__export_figures: fails when the export wrote no figure, though the CLI exited clean" {
  __project="$(likec4__fixture_project "$PROJ/figures" no_figures)"

  run likec4__export_figures "$__project"
  assert_failure
  assert_output --partial "LikeC4 exported no figure into $__project"
}

@test "likec4__export_figures: passes over a directory that does not exist" {
  run likec4__export_figures "$PROJ/adrs/0004-no-figures/figures"
  assert_success
  assert_output ""
}

@test "likec4__export_figures: fails without exporting when likec4 is not on the PATH" {
  __project="$(likec4__fixture_project "$PROJ/figures" figures)"

  PATH="$BARE_PATH" run likec4__export_figures "$__project"
  assert_failure
  assert [ ! -f "$__project/1a.png" ]
}

@test "likec4__assert_cli: passes when likec4 is on the PATH" {
  run likec4__assert_cli
  assert_success
  assert_output ""
}

@test "likec4__assert_cli: on a miss says so, how to provision it, and the npm entry ops.lock takes" {
  PATH="$BARE_PATH" run likec4__assert_cli
  assert_failure
  assert_output --partial "likec4 is not installed"
  assert_output --partial "shell/ops install likec4"
  assert_output --partial '"npm"'
  assert_output --partial '"bin": "bin/likec4.mjs"'
}

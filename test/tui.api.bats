#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/tui/api.sh"
}

@test "tui_width: the leading space, the label column and one column per cell" {
  run tui_width 2
  assert_output "49"
}

@test "tui_rule: a heavy rule as wide as a row with that many cells" {
  run tui_rule 1
  assert_output "$(printf '━%.0s' $(seq 1 37))"
}

@test "tui_row: the label set left, each cell set right in its column" {
  run tui_row jq 478 69.9%
  assert_output " jq                               478       69.9%"
}

@test "tui_row: a label alone fills only its column" {
  run tui_row Forks
  assert_output " Forks                   "
}

@test "tui_row: a cell wider than its column is not cut" {
  run tui_row x 1234567890123
  assert_output " x                       1234567890123"
}

@test "tui_row: one struct array is the label and the cells" {
  run tui_row "$(@arr jq 478 69.9%)"
  assert_output " jq                               478       69.9%"
}

@test "tui_row: a one-element struct array is a label alone" {
  run tui_row "$(@arr Forks)"
  assert_output " Forks                   "
}

@test "tui_row: a struct array cell keeps its spaces" {
  run tui_row "$(@arr "two words" 1)"
  assert_output " two words                          1"
}

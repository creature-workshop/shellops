#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/tui/api.sh"
}

@test "tui__width: the leading space, the label column and one column per cell" {
  run tui__width 2
  assert_output "49"
}

@test "tui__rule: a heavy rule as wide as a row with that many cells" {
  run tui__rule 1
  assert_output "$(printf '━%.0s' $(seq 1 37))"
}

@test "tui__row: the label set left, each cell set right in its column" {
  run tui__row jq 478 69.9%
  assert_output " jq                               478       69.9%"
}

@test "tui__row: a label alone fills only its column" {
  run tui__row Forks
  assert_output " Forks                   "
}

@test "tui__row: a cell wider than its column is not cut" {
  run tui__row x 1234567890123
  assert_output " x                       1234567890123"
}

@test "tui__row: one struct array is the label and the cells" {
  @arr files jq 478 69.9%
  run tui__row "$files"
  assert_output " jq                               478       69.9%"
}

@test "tui__row: a one-element struct array is a label alone" {
  @arr names Forks
  run tui__row "$names"
  assert_output " Forks                   "
}

@test "tui__row: a struct array cell keeps its spaces" {
  @arr value "two words" 1
  run tui__row "$value"
  assert_output " two words                          1"
}

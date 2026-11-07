#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/coverage/api.sh"
}

# A normalized report as a coverage runner's coverage_summary role prints it.
report() {
  @obj __report__obj_1 '.covered' "$2" '.total' "$3" '.suite' unit '.runner' demo
  @obj __report__obj_2 '.src/lib.rs' "$__report__obj_1"
  @obj __report__obj_3 '.covered' "$2" '.total' "$3"
  @obj __report__out \
    '.metric' "$1" \
    '.files' "$__report__obj_2" \
    '.totals' "$__report__obj_3"
  println "$__report__out"
}

@test "percent: covered over total, to two decimals" {
  run coverage__percent "$(report regions 8 9)"
  assert_output "88.89"
}

@test "percent: nothing to cover counts as fully covered" {
  run coverage__percent "$(report regions 0 0)"
  assert_output "100.00"
}

@test "percent: zero covered of something is zero" {
  run coverage__percent "$(report lines 0 12)"
  assert_output "0.00"
}

@test "summary_line: prints the line the CI coverage regex reads, naming the metric" {
  run coverage__summary_line "$(report regions 8 9)"
  assert_output "Total coverage: 88.89% (regions)"
}

@test "meets_threshold: true at the threshold" {
  run coverage__meets_threshold 90 90
  assert_output "true"
}

@test "meets_threshold: true above it" {
  run coverage__meets_threshold 90.01 90
  assert_output "true"
}

@test "meets_threshold: false just below it" {
  run coverage__meets_threshold 89.99 90
  assert_output "false"
}

@test "threshold_for: reads the threshold keyed by the report's metric" {
  @obj thresholds '.regions' 90 '.lines' 95

  run coverage__threshold_for "$(report lines 1 1)" "$thresholds"
  assert_output "95"
}

@test "threshold_for: null when the metric has no threshold" {
  @obj thresholds '.regions' 90

  run coverage__threshold_for "$(report lines 1 1)" "$thresholds"
  assert_output "null"
}

@test "gate: passes at the threshold and prints the summary line" {
  @obj thresholds '.regions' 88.89

  run coverage__gate "$(report regions 8 9)" "$thresholds"
  assert_success
  assert_output "Total coverage: 88.89% (regions)"
}

@test "gate: fails below the threshold after printing the summary line" {
  @obj thresholds '.regions' 90

  run coverage__gate "$(report regions 8 9)" "$thresholds"
  assert_failure
  assert_line --index 0 "Total coverage: 88.89% (regions)"
  assert_output --partial "Coverage 88.89% (regions) is below the 90% threshold"
}

@test "gate: a metric with no threshold is informational" {
  @obj thresholds '.regions' 90

  run coverage__gate "$(report lines 1 100)" "$thresholds"
  assert_success
  assert_output "Total coverage: 1.00% (lines)"
}

@test "gate: gates each metric against its own threshold" {
  @obj thresholds '.regions' 50 '.lines' 95

  run coverage__gate "$(report regions 8 9)" "$thresholds"
  assert_success

  run coverage__gate "$(report lines 8 9)" "$thresholds"
  assert_failure
}

@test "percent: rounds to two decimals" {
  run coverage__percent "$(report regions 2 3)"
  assert_output "66.67"

  run coverage__percent "$(report regions 1 8)"
  assert_output "12.50"

  run coverage__percent "$(report regions 999 1000)"
  assert_output "99.90"
}

@test "percent: everything covered is 100.00" {
  run coverage__percent "$(report lines 9 9)"
  assert_output "100.00"
}

@test "percent: a report without totals counts as nothing to cover" {
  @obj at4 '.metric' regions
  run coverage__percent "$at4"
  assert_output "100.00"
}

@test "meets_threshold: compares as numbers, whatever the spelling" {
  run coverage__meets_threshold 90 "90.00"
  assert_output "true"

  run coverage__meets_threshold "90.0" 90
  assert_output "true"
}

@test "meets_threshold: zero coverage meets a zero threshold" {
  run coverage__meets_threshold 0.00 0
  assert_output "true"
}

@test "meets_threshold: full coverage meets 100" {
  run coverage__meets_threshold 100.00 100
  assert_output "true"
}

@test "threshold_for: null for an empty thresholds struct" {
  @obj at5
  run coverage__threshold_for "$(report regions 1 1)" "$at5"
  assert_output "null"
}

@test "gate: an empty thresholds struct is informational" {
  @obj at6
  run coverage__gate "$(report regions 0 9)" "$at6"
  assert_success
  assert_output "Total coverage: 0.00% (regions)"
}

@test "gate: nothing to cover passes a threshold of 100" {
  @obj at7 '.regions' 100
  run coverage__gate "$(report regions 0 0)" "$at7"
  assert_success
  assert_output "Total coverage: 100.00% (regions)"
}

@test "gate: a zero threshold passes zero coverage" {
  @obj at8 '.lines' 0
  run coverage__gate "$(report lines 0 12)" "$at8"
  assert_success
}

@test "gate: compares the rounded percent it prints" {
  @obj at9 '.regions' 90
  run coverage__gate "$(report regions 89999 100000)" "$at9"
  assert_success
  assert_output "Total coverage: 90.00% (regions)"

  @obj at10 '.regions' 90
  run coverage__gate "$(report regions 8999 10000)" "$at10"
  assert_failure
  assert_line --index 0 "Total coverage: 89.99% (regions)"
}

@test "gate: a threshold that is not a number is an error, not a pass" {
  @obj at11 '.regions' lots
  run coverage__gate "$(report regions 9 9)" "$at11"
  assert_failure
  assert_output --partial "Threshold for regions is not a number: lots"
}

@test "gate: a threshold with a fraction is a number" {
  @obj at12 '.regions' 88.5
  run coverage__gate "$(report regions 8 9)" "$at12"
  assert_success
}

@test "gate: a metric with a similar name is not gated" {
  @obj at13 '.regions' 90
  run coverage__gate "$(report region 0 9)" "$at13"
  assert_success
  assert_output "Total coverage: 0.00% (region)"
}

@test "gate: the error names the report's own metric" {
  @obj at14 '.regions' 90 '.lines' 50
  run coverage__gate "$(report lines 1 9)" "$at14"
  assert_failure
  assert_output --partial "Coverage 11.11% (lines) is below the 50% threshold"
}

@test "file_entry: one file's counts, attributed to its suite and runner" {
  entry="$(coverage__file_entry 8 9 unit python)"

  assert_equal "$(@get "$entry" '.covered')" "8"
  assert_equal "$(@get "$entry" '.total')" "9"
  assert_equal "$(@get "$entry" '.suite')" "unit"
  assert_equal "$(@get "$entry" '.runner')" "python"
}

@test "report: the metric, the files and the totals, in the shape the gate reads" {
  files="$(@obj '."src/lib.py"' "$(coverage__file_entry 8 9 unit python)")"
  built="$(coverage__report lines "$files" 8 9)"

  assert_equal "$(coverage__metric "$built")" "lines"
  assert_equal "$(coverage__percent "$built")" "88.89"
  assert_equal "$(@get "$built" '.files."src/lib.py".runner')" "python"
}

#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/coverage/api.sh"
}

# A normalized report as a coverage runner's coverage_summary method prints it.
report() {
  @obj __report__src_lib_rs '.covered' "$2" '.total' "$3" '.suite' unit '.runner' demo
  @obj __report__files '.src/lib.rs' "$__report__src_lib_rs"
  @obj __report__totals '.covered' "$2" '.total' "$3"
  @obj __report__out \
    '.metric' "$1" \
    '.files' "$__report__files" \
    '.totals' "$__report__totals"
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
  @obj report '.metric' regions
  run coverage__percent "$report"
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
  @obj empty
  run coverage__threshold_for "$(report regions 1 1)" "$empty"
  assert_output "null"
}

@test "gate: an empty thresholds struct is informational" {
  @obj empty
  run coverage__gate "$(report regions 0 9)" "$empty"
  assert_success
  assert_output "Total coverage: 0.00% (regions)"
}

@test "gate: nothing to cover passes a threshold of 100" {
  @obj thresholds '.regions' 100
  run coverage__gate "$(report regions 0 0)" "$thresholds"
  assert_success
  assert_output "Total coverage: 100.00% (regions)"
}

@test "gate: a zero threshold passes zero coverage" {
  @obj thresholds '.lines' 0
  run coverage__gate "$(report lines 0 12)" "$thresholds"
  assert_success
}

@test "gate: compares the rounded percent it prints" {
  @obj thresholds '.regions' 90
  run coverage__gate "$(report regions 89999 100000)" "$thresholds"
  assert_success
  assert_output "Total coverage: 90.00% (regions)"

  @obj thresholds '.regions' 90
  run coverage__gate "$(report regions 8999 10000)" "$thresholds"
  assert_failure
  assert_line --index 0 "Total coverage: 89.99% (regions)"
}

@test "gate: a threshold that is not a number is an error, not a pass" {
  @obj thresholds '.regions' lots
  run coverage__gate "$(report regions 9 9)" "$thresholds"
  assert_failure
  assert_output --partial "Threshold for regions is not a number: lots"
}

@test "gate: a threshold with a fraction is a number" {
  @obj thresholds '.regions' 88.5
  run coverage__gate "$(report regions 8 9)" "$thresholds"
  assert_success
}

@test "gate: a metric with a similar name is not gated" {
  @obj thresholds '.regions' 90
  run coverage__gate "$(report region 0 9)" "$thresholds"
  assert_success
  assert_output "Total coverage: 0.00% (region)"
}

@test "gate: the error names the report's own metric" {
  @obj thresholds '.regions' 90 '.lines' 50
  run coverage__gate "$(report lines 1 9)" "$thresholds"
  assert_failure
  assert_output --partial "Coverage 11.11% (lines) is below the 50% threshold"
}

@test "file_entry: one file's counts, attributed to its suite and runner" {
  entry="$(coverage__file_entry 8 9 unit python)"

  @get covered "$entry" '.covered'
  assert_equal "$covered" "8"
  @get total "$entry" '.total'
  assert_equal "$total" "9"
  @get suite "$entry" '.suite'
  assert_equal "$suite" "unit"
  @get runner "$entry" '.runner'
  assert_equal "$runner" "python"
}

@test "report: the metric, the files and the totals, in the shape the gate reads" {
  @obj files '."src/lib.py"' "$(coverage__file_entry 8 9 unit python)"
  built="$(coverage__report lines "$files" 8 9)"

  assert_equal "$(coverage__metric "$built")" "lines"
  assert_equal "$(coverage__percent "$built")" "88.89"
  @get runner "$built" '.files."src/lib.py".runner'
  assert_equal "$runner" "python"
}

# A report of one metric over the files given as path=covered/total pairs, from suite demo.
report_of() {
  local metric="$1" files covered=0 total=0 pair
  shift
  @obj files
  for pair in "$@"; do
    @set files "$files" ".\"${pair%%=*}\"" "$(coverage__file_entry "$(echo "${pair#*=}" | cut -d/ -f1)" "$(echo "${pair#*=}" | cut -d/ -f2)" demo demo)"
    covered=$((covered + $(echo "${pair#*=}" | cut -d/ -f1)))
    total=$((total + $(echo "${pair#*=}" | cut -d/ -f2)))
  done
  coverage__report "$metric" "$files" "$covered" "$total"
}

@test "merge: unions the files of several reports and sums the totals over the union" {
  @arr reports "$(report_of lines a.py=8/10)" "$(report_of lines b.py=2/2)"
  merged="$(coverage__merge "$reports")"

  assert_equal "$(coverage__metric "$merged")" "lines"
  @get covered "$merged" '.totals.covered'
  assert_equal "$covered" "10"
  @get total "$merged" '.totals.total'
  assert_equal "$total" "12"
  @get b_covered "$merged" '.files."b.py".covered'
  assert_equal "$b_covered" "2"
}

@test "merge: a file two reports measured counts once, at the entry that covers more" {
  @arr reports "$(report_of lines a.py=3/10)" "$(report_of lines a.py=8/10)" "$(report_of lines a.py=5/10)"
  merged="$(coverage__merge "$reports")"

  @get covered "$merged" '.files."a.py".covered'
  assert_equal "$covered" "8"
  @get total "$merged" '.totals.total'
  assert_equal "$total" "10"
}

@test "merge: reports of different metrics are refused, naming both" {
  @arr reports "$(report_of lines a.py=8/10)" "$(report_of regions b.rs=2/2)"
  run coverage__merge "$reports"
  assert_failure
  assert_output --partial "measures regions where the first measures lines"
}

@test "merge: nothing to merge is an error" {
  @arr empty
  run coverage__merge "$empty"
  assert_failure
  assert_output --partial "no report to merge"
}

@test "under: cuts a report to the files under the paths, a directory or the file itself" {
  whole="$(report_of lines workshop/plan.py=8/10 workshop/ops.py=1/2 dashboard/api.py=4/4 README.md=0/1)"
  @arr paths workshop dashboard/api.py
  cut="$(coverage__under "$whole" "$paths")"

  @get covered "$cut" '.totals.covered'
  assert_equal "$covered" "13"
  @get total "$cut" '.totals.total'
  assert_equal "$total" "16"
  @get readme "$cut" '.files."README.md"' absent
  assert_equal "$readme" "absent"
}

# Areas as areas__compute_areas prints them: workshop at 90, its plan at 97.5, dashboard at 90, docs inert.
areas() {
  @arr __areas__paths workshop
  @obj __areas__coverage '.min' 90
  @obj __areas__workshop '.paths' "$__areas__paths" '.inert' false '.coverage' "$__areas__coverage"
  @arr __areas__paths workshop/plan.py
  @obj __areas__coverage '.min' 97.5
  @obj __areas__workshop_plan '.paths' "$__areas__paths" '.inert' false '.coverage' "$__areas__coverage"
  @arr __areas__paths dashboard
  @obj __areas__coverage '.min' 90
  @obj __areas__dashboard '.paths' "$__areas__paths" '.inert' false '.coverage' "$__areas__coverage"
  @arr __areas__paths README.md
  @obj __areas__coverage '.min' 90
  @obj __areas__docs '.paths' "$__areas__paths" '.inert' true '.coverage' "$__areas__coverage"
  @obj __areas__out \
    '.workshop' "$__areas__workshop" \
    '."workshop.plan"' "$__areas__workshop_plan" \
    '.dashboard' "$__areas__dashboard" \
    '.docs' "$__areas__docs"
  println "$__areas__out"
}

@test "gate_areas: prints each gated area's percent and floor, and passes when all hold" {
  run coverage__gate_areas "$(report_of lines workshop/plan.py=40/41 workshop/ops.py=18/20 dashboard/api.py=9/10 README.md=0/1)" "$(areas)"
  assert_success
  assert_line "workshop: 95.08% (lines), floor 90"
  assert_line "workshop.plan: 97.56% (lines), floor 97.5"
  assert_line "dashboard: 90.00% (lines), floor 90"
  refute_output --partial "docs:"
}

@test "gate_areas: fails after the last line, naming every area below its floor" {
  run coverage__gate_areas "$(report_of lines workshop/plan.py=38/41 workshop/ops.py=18/20 dashboard/api.py=8/10)" "$(areas)"
  assert_failure
  assert_line "workshop.plan: 92.68% (lines), floor 97.5"
  assert_output --partial "Coverage below the floor in: workshop.plan, dashboard"
}

@test "gate_areas: an area the report measured nothing of says so and passes" {
  run coverage__gate_areas "$(report_of lines workshop/plan.py=41/41)" "$(areas)"
  assert_success
  assert_line "dashboard: no measured files"
}

@test "gate_areas: an area asking for branch coverage against a lines report is an error" {
  @arr paths desktop
  @obj coverage '.min' 90 '.mode' branch
  @obj pane '.paths' "$paths" '.inert' false '.coverage' "$coverage"
  @obj branchy '.pane' "$pane"
  run coverage__gate_areas "$(report_of lines desktop/a.js=1/1)" "$branchy"
  assert_failure
  assert_output --partial "area pane asks for branch coverage and the report measures lines"
}

@test "overlay: the run's files replace the baseline's, the rest of the baseline stays, totals follow" {
  baseline="$(report_of lines a.py=8/10 b.py=2/2 c.py=0/4)"
  run_report="$(report_of lines a.py=10/10 d.py=1/1)"
  overlaid="$(coverage__overlay "$baseline" "$run_report")"

  @get covered "$overlaid" '.files."a.py".covered'
  assert_equal "$covered" "10"
  @get c_covered "$overlaid" '.files."c.py".covered'
  assert_equal "$c_covered" "0"
  @get d_covered "$overlaid" '.files."d.py".covered'
  assert_equal "$d_covered" "1"
  @get totals_covered "$overlaid" '.totals.covered'
  assert_equal "$totals_covered" "13"
  @get total "$overlaid" '.totals.total'
  assert_equal "$total" "17"
}

@test "overlay: a run of another metric than the baseline is refused" {
  run coverage__overlay "$(report_of lines a.py=8/10)" "$(report_of regions a.rs=1/1)"
  assert_failure
  assert_output --partial "baseline measures lines and the run measures regions"
}

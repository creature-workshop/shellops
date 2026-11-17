#!/usr/bin/env bats

# Reading a directory of records and rolling them up
# (lib/testing/metrics/aggregate.sh). Records and rollup are the two halves of
# the one aggregation job -- what was absorbed, and what it sums to -- so they
# share this file the way they share that module.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/metrics/fixtures.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

# The fixtures, bound to this harness's metrics directory.
write_record() {
  testing__metrics__fixture_record "$TESTING_METRICS_DIR" "$@"
}

stage_record() {
  testing__metrics__fixture_staged_record "$TESTING_METRICS_DIR" "$@"
}

# The rollup of the records the module reads back, in the test's own shell,
# where the module is imported.
the_rollup() {
  testing__metrics__rollup "$(testing__metrics__records)"
}

rollup_no_records() {
  @arr __rollup_no_records__empty
  picked "$(testing__metrics__rollup "$__rollup_no_records__empty")" runs selection_ratio top_reason
}

@test "records: an absent directory yields no records" {
  run testing__metrics__records
  assert_success
  assert_struct '[]'
}

@test "records: reads the records it wrote" {
  write_record selected impacted_areas 3 40 12 passed

  run plucked "$(testing__metrics__records)" .selection.reason
  assert_success
  assert_struct '["impacted_areas"]'
}

@test "records: a file the schema rejects is skipped, not absorbed" {
  stage_record one selected impacted_areas 3 40 12
  printf '%s\n' '{"run":{}}' > "$TESTING_METRICS_DIR/20260816T120000Z-bad.json"

  run --separate-stderr count_at "$(testing__metrics__records)"
  assert_success
  assert_output '1'
}

@test "records: a file that does not parse at all is skipped, not absorbed" {
  stage_record one selected impacted_areas 3 40 12
  printf '%s\n' 'not json {' > "$TESTING_METRICS_DIR/20260816T120000Z-broken.json"

  run --separate-stderr count_at "$(testing__metrics__records)"
  assert_success
  assert_output '1'
}

@test "records: come back in name order, so staging order cannot reorder runs" {
  stage_record b-second selected impacted_areas 4 40 30
  stage_record a-first full_suite no_labels 40 40 100

  run plucked "$(testing__metrics__records)" .run.id
  assert_success
  assert_struct '["a-first","b-second"]'
}

@test "rollup: a run that selected nothing counts as a run, not in the ratio" {
  stage_record nothing none no_impacted_tests 0 40 1

  run picked "$(the_rollup)" runs selection_ratio
  assert_success
  assert_struct '{"runs":1,"selection_ratio":null}'
}

@test "rollup: counts runs by the mode they ran in" {
  stage_record narrow selected impacted_areas 4 40 30
  stage_record wide full_suite no_labels 40 40 100

  run picked "$(the_rollup)" runs selected_runs full_suite_runs
  assert_success
  assert_struct '{"runs":2,"selected_runs":1,"full_suite_runs":1}'
}

@test "rollup: the selection ratio covers only the narrowed runs" {
  stage_record narrow selected impacted_areas 4 40 30
  stage_record wide full_suite no_labels 40 40 100

  run picked "$(the_rollup)" selected_tests selectable_tests selection_ratio
  assert_success
  assert_struct '{"selected_tests":4,"selectable_tests":40,"selection_ratio":0.1}'
}

@test "rollup: with no narrowed run the ratio is unmeasured, not zero" {
  stage_record wide full_suite no_labels 40 40 100

  run json_at "$(the_rollup)" .selection_ratio
  assert_success
  assert_output 'null'
}

@test "rollup: time saved is measured against the full-suite runs" {
  stage_record narrow selected impacted_areas 4 40 30
  stage_record wide full_suite no_labels 40 40 100

  run picked "$(the_rollup)" full_suite_baseline_seconds seconds_saved
  assert_success
  assert_struct '{"full_suite_baseline_seconds":100,"seconds_saved":70}'
}

@test "rollup: with no full-suite baseline time saved is unmeasured" {
  stage_record narrow selected impacted_areas 4 40 30

  run json_at "$(the_rollup)" .seconds_saved
  assert_success
  assert_output 'null'
}

@test "rollup: a narrowed run slower than the baseline saves nothing, not negative time" {
  stage_record narrow selected impacted_areas 4 40 120
  stage_record wide full_suite no_labels 40 40 100

  run json_at "$(the_rollup)" .seconds_saved
  assert_success
  assert_output '0'
}

@test "rollup: reports the decision the most runs reached" {
  stage_record wide-one full_suite no_labels 40 40 100
  stage_record wide-two full_suite no_labels 40 40 100 failed
  stage_record narrow selected impacted_areas 4 40 30

  run picked "$(the_rollup)" top_reason failed_runs
  assert_success
  assert_struct '{"top_reason":{"reason":"no_labels","runs":2},"failed_runs":1}'
}

# Marks a staged record's selection as reached through an additive config edit.
mark_additive() {
  __mark_additive__file="$TESTING_METRICS_DIR/20260816T120000Z-$1.json"
  __mark_additive__record="$(cat "$__mark_additive__file")"
  @wrap __mark_additive__selection_config_edit additive
  @set __mark_additive__out "$__mark_additive__record" '.selection.config_edit' "$__mark_additive__selection_config_edit"
  println "$__mark_additive__out" > "$__mark_additive__file"
}

@test "rollup: counts the runs that selected through an additive config edit" {
  stage_record a selected impacted_areas 3 10 40
  mark_additive a
  stage_record b full_suite config_changed 10 10 90
  stage_record c full_suite no_labels 10 10 90
  mark_additive c

  run picked "$(the_rollup)" additive_config_runs reasons
  assert_success
  assert_struct '{"additive_config_runs":2,"reasons":{"config_changed":1,"impacted_areas":1,"no_labels":1}}'
}

@test "rollup: flaky tests are summed across every run's rows" {
  stage_record narrow selected impacted_areas 4 40 30
  stage_record wide full_suite no_labels 40 40 100
  for f in "$TESTING_METRICS_DIR"/*.json; do
    json_file_with "$f" "$f.tmp" .suites '[{"suite":"engine","runner":"nextest","selected":null,"total":null,"duration_seconds":1,"status":"passed","flaky":2},{"suite":"unit","runner":"bats","selected":null,"total":null,"duration_seconds":1,"status":"passed"}]'
    mv "$f.tmp" "$f"
  done

  run json_at "$(the_rollup)" .flaky_tests
  assert_success
  assert_output '4'
}

@test "rollup: no records at all is a zeroed but well-formed block" {
  run rollup_no_records
  assert_success
  assert_struct '{"runs":0,"selection_ratio":null,"top_reason":null}'
}

# The verdict fixture, bound to this harness's metrics directory.
judge() {
  testing__metrics__fixture_verdict "$TESTING_METRICS_DIR" "$@"
}

@test "rollup: the clean streak counts the narrowed runs judged clean since the last escape, in run order" {
  stage_record a selected impacted_areas 3 10 40
  @arr empty
  judge a "$empty"
  stage_record b selected impacted_areas 3 10 40
  @arr paths test/x.bats
  judge b "$paths"
  stage_record c selected impacted_areas 3 10 40
  @arr empty
  judge c "$empty"
  stage_record d full_suite config_changed 10 10 90
  @arr empty
  judge d "$empty"
  stage_record e selected impacted_areas 3 10 40
  @arr empty
  judge e "$empty"
  stage_record f selected impacted_areas 3 10 40

  run picked "$(the_rollup)" clean_streak escapes escape_runs unverdicted_runs last_escape_at
  assert_success
  assert_struct '{"clean_streak":2,"escapes":1,"escape_runs":1,"unverdicted_runs":1,"last_escape_at":"2026-08-16T12:00:00Z"}'
}

@test "rollup: with no escape recorded the streak runs from the first judged run, and the last escape is null" {
  stage_record a selected impacted_areas 3 10 40
  @arr empty
  judge a "$empty"
  stage_record b full_suite config_changed 10 10 90
  stage_record c selected impacted_areas 3 10 40
  @arr empty
  judge c "$empty"

  run picked "$(the_rollup)" clean_streak escape_runs last_escape_at
  assert_success
  assert_struct '{"clean_streak":2,"escape_runs":0,"last_escape_at":null}'
}

@test "rollup: runs without a verdict make no streak, and are counted as such" {
  stage_record a selected impacted_areas 3 10 40
  stage_record b selected impacted_areas 3 10 40

  run picked "$(the_rollup)" clean_streak unverdicted_runs
  assert_success
  assert_struct '{"clean_streak":0,"unverdicted_runs":2}'
}

@test "rollup: an inert run counts in the streak like a narrowed one: clean extends it, an escape restarts it, no verdict is counted apart" {
  stage_record a selected impacted_areas 3 10 40
  @arr empty
  judge a "$empty"
  stage_record b none no_impacted_tests 0 10 1
  @arr empty
  judge b "$empty"
  stage_record c none no_impacted_tests 0 10 1
  @arr paths test/x.bats
  judge c "$paths"
  stage_record d none no_impacted_tests 0 10 1
  @arr empty
  judge d "$empty"
  stage_record e selected impacted_areas 3 10 40
  @arr empty
  judge e "$empty"
  stage_record f none no_impacted_tests 0 10 1

  run picked "$(the_rollup)" clean_streak escape_runs unverdicted_runs selected_runs full_suite_runs
  assert_success
  assert_struct '{"clean_streak":2,"escape_runs":1,"unverdicted_runs":1,"selected_runs":2,"full_suite_runs":0}'
}

# A staged record of run $1 that names review $2.
stage_review_record() {
  stage_record "$1" selected impacted_areas 3 10 40
  @encode_string __stage_review_record__review "$2"
  json_file_with "$TESTING_METRICS_DIR/20260816T120000Z-$1.json" "$TESTING_METRICS_DIR/20260816T120000Z-$1.json" \
    .run.review "$__stage_review_record__review"
}

# A shard's record: run $1 as shard $3 of $4 of pipeline $2, with $5 tests
# selected of 10 and one suite row naming the files in $6 (comma-separated),
# of status $7 (passed unless given).
stage_shard() {
  stage_record "$1" selected impacted_areas "$5" 10 40 "${7:-passed}"
  @encode_string __stage_shard__pipeline "$2"
  @obj __stage_shard__shard .index "$3" .total "$4"
  @split __stage_shard__tests "$(printf '%s\n' "$6" | tr ',' '\n')"
  @obj __stage_shard__row \
    .suite unit .runner bats .selected "$5" .total 10 .duration_seconds 40 \
    .status "${7:-passed}" .escape_key file-path .tests "$__stage_shard__tests"
  @arr __stage_shard__suites "$__stage_shard__row"
  json_file_with "$TESTING_METRICS_DIR/20260816T120000Z-$1.json" "$TESTING_METRICS_DIR/20260816T120000Z-$1.json" \
    .run.review '"42"' \
    .run.pipeline "$__stage_shard__pipeline" \
    .run.shard "$__stage_shard__shard" \
    .suites "$__stage_shard__suites"
}

@test "records: the shards of one pipeline fold into one run, beside the runs that were one job" {
  stage_record a full_suite no_config 10 10 60
  stage_shard b 7 1 2 2 "test/a.bats,test/b.bats"
  stage_shard c 7 2 2 1 "test/c.bats" failed
  stage_record d full_suite no_config 10 10 60

  run plucked "$(testing__metrics__records)" .run.id
  assert_success
  assert_struct '["a","b","d"]'

  folded="$(json_at "$(testing__metrics__records)" '.[1]')"
  run shaped "$folded" shard .run.shard status .run.status selected .selection.selected total .selection.total tests '.suites[0].tests' row_status '.suites[0].status' row_selected '.suites[0].selected'
  assert_success
  assert_struct '{"shard":null,"status":"failed","selected":3,"total":10,"tests":["test/a.bats","test/b.bats","test/c.bats"],"row_status":"failed","row_selected":3}'
  assert_equal "$(count_at "$folded" .suites)" 1
}

@test "records: a folded run counts once in the rollup" {
  stage_shard b 7 1 2 2 "test/a.bats,test/b.bats"
  stage_shard c 7 2 2 1 "test/c.bats"

  run picked "$(the_rollup)" runs selected_runs selected_tests selectable_tests
  assert_success
  assert_struct '{"runs":1,"selected_runs":1,"selected_tests":3,"selectable_tests":10}'
}

@test "records: the verdict any shard carries is the folded run's" {
  stage_shard b 7 1 2 2 "test/a.bats,test/b.bats"
  stage_shard c 7 2 2 1 "test/c.bats"
  testing__metrics__fixture_verdict "$TESTING_METRICS_DIR" b '["test/x.bats"]'

  run json_at "$(testing__metrics__records)" '.[0].escapes'
  assert_success
  assert_struct '["test/x.bats"]'
}

@test "run_files: a run that was one job is its own file; a sharded run is every shard's file of its pipeline" {
  stage_review_record a 42
  stage_shard b 7 1 2 2 "test/a.bats"
  stage_shard c 7 2 2 1 "test/c.bats"
  stage_shard d 8 1 1 1 "test/d.bats"

  run testing__metrics__run_files "$TESTING_METRICS_DIR/20260816T120000Z-a.json"
  assert_success
  assert_output "$TESTING_METRICS_DIR/20260816T120000Z-a.json"

  run testing__metrics__run_files "$TESTING_METRICS_DIR/20260816T120000Z-c.json"
  assert_success
  assert_output "$(printf '%s\n%s' "$TESTING_METRICS_DIR/20260816T120000Z-b.json" "$TESTING_METRICS_DIR/20260816T120000Z-c.json")"

  run testing__metrics__run_files ""
  assert_success
  assert_output ""
}

@test "record_files_for_review and latest_record_files: every shard of the review's newest run" {
  stage_review_record a 42
  stage_shard b 7 1 2 2 "test/a.bats"
  stage_shard c 7 2 2 1 "test/c.bats"

  run testing__metrics__record_files_for_review 42
  assert_success
  assert_output "$(printf '%s\n%s' "$TESTING_METRICS_DIR/20260816T120000Z-b.json" "$TESTING_METRICS_DIR/20260816T120000Z-c.json")"

  run testing__metrics__latest_record_files
  assert_success
  assert_output "$(printf '%s\n%s' "$TESTING_METRICS_DIR/20260816T120000Z-b.json" "$TESTING_METRICS_DIR/20260816T120000Z-c.json")"

  run testing__metrics__fold_files "$(testing__metrics__record_files_for_review 42)"
  assert_success
  assert_equal "$(json_at "$(json_of "$output")" .selection.selected)" '3'
}

@test "record_file_for_review: the newest record of the review, by name order" {
  stage_review_record a 42
  stage_review_record b 42
  stage_review_record c 43

  run testing__metrics__record_file_for_review 42
  assert_success
  assert_output "$TESTING_METRICS_DIR/20260816T120000Z-b.json"
}

@test "record_file_for_review: nothing for a review the directory holds no record of, or with no directory" {
  run testing__metrics__record_file_for_review 42
  assert_success
  assert_output ""

  stage_review_record a 43
  run testing__metrics__record_file_for_review 42
  assert_success
  assert_output ""
}

@test "record_file_for_review: a record the schema rejects names no review" {
  stage_review_record a 42
  echo '{"run":{"review":"42"}}' > "$TESTING_METRICS_DIR/20260816T120000Z-z.json"

  run testing__metrics__record_file_for_review 42
  assert_success
  assert_output "$TESTING_METRICS_DIR/20260816T120000Z-a.json"
}

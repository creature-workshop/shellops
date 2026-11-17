#!/usr/bin/env bats

# Writing a run's record: observation rows assembled and emitted
# (lib/testing/metrics/observation.sh + record.sh).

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

# The record fixture, bound to this harness's metrics directory.
write_record() {
  testing__metrics__fixture_record "$TESTING_METRICS_DIR" "$@"
}

# The single record the case wrote.
the_record() {
  cat "$TESTING_METRICS_DIR"/*.json
}

# Points the metrics directory at a path that cannot be created, by making its
# parent a regular file: mkdir -p then fails with ENOTDIR for any user. Denying
# write permission on a real parent directory would not do, because CI runs as
# root, for whom the mode bits are advisory and the directory gets created.
#
# The export lives in a helper, not a @test body, so shellcheck does not read it
# as a subshell-local modification of a variable the module reads (SC2030/SC2031).
deny_metrics_dir() {
  export TESTING_METRICS_DIR="$TEST_TMP/denied/metrics"
  : > "$TEST_TMP/denied"
}

@test "emit: writes one schema-valid record naming the decision" {
  write_record selected impacted_areas 3 40 12 passed

  run shaped "$(the_record)" mode .selection.mode reason .selection.reason selected .selection.selected total .selection.total areas .selection.areas
  assert_success
  assert_struct '{"mode":"selected","reason":"impacted_areas","selected":3,"total":40,"areas":["lib"]}'
}

@test "emit: the record validates against its schema" {
  write_record full_suite no_labels 40 40 30 passed

  run printing @load "$(ls "$TESTING_METRICS_DIR"/*.json)" "$SHELLOPS_DIR/schema/testing-metrics.schema.json"
  assert_success
}

@test "emit: records the suite row's runner, counts, duration, and status" {
  write_record selected impacted_areas 2 40 7 failed

  run picked "$(json_at "$(the_record)" '.suites[0]')" suite runner selected total duration_seconds status
  assert_success
  assert_struct '{"suite":"unit","runner":"bats","selected":2,"total":40,"duration_seconds":7,"status":"failed"}'
}

@test "emit: a narrowed suite records the files it selected" {
  __emit_files__run="$(testing__metrics__begin)"
  @arr paths test/a.bats test/b.bats
  __emit_files__row="$(testing__metrics__suite_row unit bats 2 40 "$(time__epoch_seconds)" passed \
    "$paths")"
  @arr areas lib
  @false dispatch
  @obj __emit_files__decision \
    '.mode' selected \
    '.reason' impacted_areas \
    '.areas' "$areas" \
    '.dispatch' "$dispatch" \
    '.status' passed
  @arr list "$__emit_files__row"
  testing__metrics__emit \
    "$__emit_files__run" \
    "$__emit_files__decision" \
    "$list" \
    > /dev/null

  run json_at "$(the_record)" '.suites[0].tests'
  assert_success
  assert_struct '["test/a.bats","test/b.bats"]'
}

@test "emit: a full-suite run records no file list" {
  write_record full_suite forced 40 40 30 passed

  run has_member "$(the_record)" '.suites[0]' tests
  assert_success
  assert_output 'false'
}

@test "emit: a decision naming the areas that widened the run carries them on the record, and the record validates" {
  __emit_widened__run="$(testing__metrics__begin)"
  __emit_widened__row="$(testing__metrics__suite_row unit bats 40 40 "$(time__epoch_seconds)" passed "")"
  @arr areas lib
  @wrap area lib
  @arr files lib/log/api.sh
  @obj first '.area' "$area" '.files' "$files"
  @arr widened_by "$first"
  @false dispatch
  @obj __emit_widened__decision \
    '.mode' full_suite \
    '.reason' full_suite_area \
    '.areas' "$areas" \
    '.widened_by' "$widened_by" \
    '.dispatch' "$dispatch" \
    '.status' passed
  @arr list "$__emit_widened__row"
  testing__metrics__emit \
    "$__emit_widened__run" \
    "$__emit_widened__decision" \
    "$list" \
    > /dev/null

  run json_at "$(the_record)" .selection.widened_by
  assert_success
  assert_struct '[{"area":"lib","files":["lib/log/api.sh"]}]'
}

@test "emit: a decision naming what each selector claimed and contributed carries it on the record, and the record validates" {
  __emit_selectors__run="$(testing__metrics__begin)"
  @arr paths test/a.bats
  __emit_selectors__row="$(testing__metrics__suite_row unit bats 1 40 "$(time__epoch_seconds)" passed "$paths")"
  @arr areas lib
  @wrap id areas
  @wrap confidence prior
  @wrap mode active
  @arr claimed lib/a.sh
  @arr unit test/a.bats
  @obj tests '.unit' "$unit"
  @obj first '.id' "$id" '.confidence' "$confidence" '.mode' "$mode" '.claimed' "$claimed" '.tests' "$tests"
  @arr selectors "$first"
  @false dispatch
  @obj __emit_selectors__decision \
    '.mode' selected \
    '.reason' impacted_areas \
    '.areas' "$areas" \
    '.selectors' "$selectors" \
    '.dispatch' "$dispatch" \
    '.status' passed
  @arr list "$__emit_selectors__row"
  testing__metrics__emit \
    "$__emit_selectors__run" \
    "$__emit_selectors__decision" \
    "$list" \
    > /dev/null

  run json_at "$(the_record)" .selection.selectors
  assert_success
  assert_struct '[{"id":"areas","confidence":"prior","mode":"active","claimed":["lib/a.sh"],"tests":{"unit":["test/a.bats"]}}]'
}

@test "emit: a runner without a file layout counts nothing rather than zero" {
  __emit_null__run="$(testing__metrics__begin)"
  __emit_null__row="$(testing__metrics__suite_row engine cargo "" "" "$(time__epoch_seconds)" passed "")"
  @arr no_areas
  @false dispatch
  @obj __emit_null__decision \
    '.mode' full_suite \
    '.reason' forced \
    '.areas' "$no_areas" \
    '.dispatch' "$dispatch" \
    '.status' passed
  @arr list "$__emit_null__row"
  testing__metrics__emit \
    "$__emit_null__run" \
    "$__emit_null__decision" \
    "$list" \
    > /dev/null

  run shaped "$(the_record)" suite '.suites[0].selected' run .selection.selected
  assert_success
  assert_struct '{"suite":null,"run":null}'
}

@test "emit: the forge context is null outside CI" {
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID CI_COMMIT_SHA CI_PIPELINE_ID
  write_record full_suite no_config 40 40 5 passed

  run shaped "$(the_record)" r .run.review c .run.commit p .run.pipeline
  assert_success
  assert_struct '{"r":null,"c":null,"p":null}'
}

@test "emit: the forge context is recorded as strings in CI" {
  export CI_MERGE_REQUEST_IID=217 CI_COMMIT_SHA=abc123 CI_PIPELINE_ID=1401
  write_record selected impacted_areas 3 40 5 passed

  run shaped "$(the_record)" r .run.review c .run.commit p .run.pipeline
  assert_success
  assert_struct '{"r":"217","c":"abc123","p":"1401"}'
}

@test "emit: a job that is one of several parallel jobs records its shard; one that is not records null" {
  unset CI_NODE_INDEX CI_NODE_TOTAL
  write_record selected impacted_areas 3 40 5 passed

  run json_at "$(the_record)" .run.shard
  assert_success
  assert_struct 'null'

  rm -f "$TESTING_METRICS_DIR"/*.json
  export CI_NODE_INDEX=2 CI_NODE_TOTAL=4
  write_record selected impacted_areas 3 40 5 passed

  run json_at "$(the_record)" .run.shard
  assert_success
  assert_struct '{"index":2,"total":4}'
}

@test "emit: dispatch being off is recorded, not omitted" {
  write_record full_suite no_labels 40 40 5 passed

  run json_at "$(the_record)" .run.dispatch
  assert_success
  assert_output 'false'
}

@test "emit: refuses a record the schema rejects, and writes nothing" {
  __emit_invalid__run="$(testing__metrics__begin)"
  @arr areas lib
  @false dispatch
  @obj __emit_invalid__decision \
    '.mode' bogus \
    '.reason' impacted_areas \
    '.areas' "$areas" \
    '.dispatch' "$dispatch" \
    '.status' passed
  @arr empty
  run --separate-stderr testing__metrics__emit \
    "$__emit_invalid__run" \
    "$__emit_invalid__decision" \
    "$empty"
  assert_success
  assert_output ""
  [ ! -e "$TESTING_METRICS_DIR" ]
}

@test "emit: an unwritable directory warns and leaves the run alone" {
  deny_metrics_dir
  __emit_denied__run="$(testing__metrics__begin)"
  @arr no_areas
  @false dispatch
  @obj __emit_denied__decision \
    '.mode' full_suite \
    '.reason' forced \
    '.areas' "$no_areas" \
    '.dispatch' "$dispatch" \
    '.status' passed
  @arr empty
  run testing__metrics__emit \
    "$__emit_denied__run" \
    "$__emit_denied__decision" \
    "$empty"
  assert_success
  assert_output --partial "cannot create"
}

@test "emit: a second call in the same shell does not inherit the first call's suites" {
  CI_JOB_ID=1 write_record selected impacted_areas 2 40 5 passed
  __emit_second__run="$(testing__metrics__begin)"
  @arr no_areas
  @false dispatch
  @obj __emit_second__decision \
    '.mode' none \
    '.reason' no_impacted_tests \
    '.areas' "$no_areas" \
    '.dispatch' "$dispatch" \
    '.status' passed
  @arr empty
  CI_JOB_ID=2 testing__metrics__emit \
    "$__emit_second__run" \
    "$__emit_second__decision" \
    "$empty" \
    > /dev/null

  records="$(testing__metrics__records)"
  assert_equal "$(count_at "$records" '.[0].suites')" 1
  assert_equal "$(count_at "$records" '.[1].suites')" 0
}

@test "emit: started_at is an ISO-8601 UTC timestamp" {
  write_record full_suite forced 40 40 5 passed

  run text_at "$(the_record)" .run.started_at
  assert_success
  assert_output --regexp '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
}

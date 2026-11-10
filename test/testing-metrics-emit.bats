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

# jq over the single record the case wrote, and over every record it wrote:
# both run in the test's own shell, where the module is imported.
record_field() {
  jq -c "$1" "$TESTING_METRICS_DIR"/*.json
}

record_text() {
  jq -r "$1" "$TESTING_METRICS_DIR"/*.json
}

records_field() {
  testing__metrics__records | jq -c "$1"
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

  run record_field '{mode: .selection.mode, reason: .selection.reason, selected: .selection.selected, total: .selection.total, areas: .selection.areas}'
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

  run record_field '.suites[0] | {suite, runner, selected, total, duration_seconds, status}'
  assert_success
  assert_struct '{"suite":"unit","runner":"bats","selected":2,"total":40,"duration_seconds":7,"status":"failed"}'
}

@test "emit: a narrowed suite records the files it selected" {
  __emit_files__run="$(testing__metrics__begin)"
  @arr at1 test/a.bats test/b.bats
  __emit_files__row="$(testing__metrics__suite_row unit bats 2 40 "$(time__epoch_seconds)" passed \
    "$at1")"
  @arr at2 lib
  @false at3
  @obj __emit_files__decision \
    '.mode' selected \
    '.reason' impacted_areas \
    '.areas' "$at2" \
    '.dispatch' "$at3" \
    '.status' passed
  @arr at4 "$__emit_files__row"
  testing__metrics__emit \
    "$__emit_files__run" \
    "$__emit_files__decision" \
    "$at4" \
    > /dev/null

  run record_field '.suites[0].tests'
  assert_success
  assert_struct '["test/a.bats","test/b.bats"]'
}

@test "emit: a full-suite run records no file list" {
  write_record full_suite forced 40 40 30 passed

  run record_field '.suites[0] | has("tests")'
  assert_success
  assert_output 'false'
}

@test "emit: a decision naming the areas that widened the run carries them on the record, and the record validates" {
  __emit_widened__run="$(testing__metrics__begin)"
  __emit_widened__row="$(testing__metrics__suite_row unit bats 40 40 "$(time__epoch_seconds)" passed "")"
  @arr at5 lib
  @wrap at6 lib
  @arr at7 lib/log/api.sh
  @obj at8 '.area' "$at6" '.files' "$at7"
  @arr at9 "$at8"
  @false at10
  @obj __emit_widened__decision \
    '.mode' full_suite \
    '.reason' full_suite_area \
    '.areas' "$at5" \
    '.widened_by' "$at9" \
    '.dispatch' "$at10" \
    '.status' passed
  @arr at11 "$__emit_widened__row"
  testing__metrics__emit \
    "$__emit_widened__run" \
    "$__emit_widened__decision" \
    "$at11" \
    > /dev/null

  run record_field '.selection.widened_by'
  assert_success
  assert_struct '[{"area":"lib","files":["lib/log/api.sh"]}]'
}

@test "emit: a decision naming what each selector claimed and contributed carries it on the record, and the record validates" {
  __emit_selectors__run="$(testing__metrics__begin)"
  @arr at12 test/a.bats
  __emit_selectors__row="$(testing__metrics__suite_row unit bats 1 40 "$(time__epoch_seconds)" passed "$at12")"
  @arr at13 lib
  @wrap at14 areas
  @wrap at15 prior
  @wrap at16 active
  @arr at17 lib/a.sh
  @arr at18 test/a.bats
  @obj at19 '.unit' "$at18"
  @obj at20 '.id' "$at14" '.confidence' "$at15" '.mode' "$at16" '.claimed' "$at17" '.tests' "$at19"
  @arr at21 "$at20"
  @false at22
  @obj __emit_selectors__decision \
    '.mode' selected \
    '.reason' impacted_areas \
    '.areas' "$at13" \
    '.selectors' "$at21" \
    '.dispatch' "$at22" \
    '.status' passed
  @arr at23 "$__emit_selectors__row"
  testing__metrics__emit \
    "$__emit_selectors__run" \
    "$__emit_selectors__decision" \
    "$at23" \
    > /dev/null

  run record_field '.selection.selectors'
  assert_success
  assert_struct '[{"id":"areas","confidence":"prior","mode":"active","claimed":["lib/a.sh"],"tests":{"unit":["test/a.bats"]}}]'
}

@test "emit: a runner without a file layout counts nothing rather than zero" {
  __emit_null__run="$(testing__metrics__begin)"
  __emit_null__row="$(testing__metrics__suite_row engine cargo "" "" "$(time__epoch_seconds)" passed "")"
  @arr at24
  @false at25
  @obj __emit_null__decision \
    '.mode' full_suite \
    '.reason' forced \
    '.areas' "$at24" \
    '.dispatch' "$at25" \
    '.status' passed
  @arr at26 "$__emit_null__row"
  testing__metrics__emit \
    "$__emit_null__run" \
    "$__emit_null__decision" \
    "$at26" \
    > /dev/null

  run record_field '{suite: .suites[0].selected, run: .selection.selected}'
  assert_success
  assert_struct '{"suite":null,"run":null}'
}

@test "emit: the forge context is null outside CI" {
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID CI_COMMIT_SHA CI_PIPELINE_ID
  write_record full_suite no_config 40 40 5 passed

  run record_field '{r: .run.review, c: .run.commit, p: .run.pipeline}'
  assert_success
  assert_struct '{"r":null,"c":null,"p":null}'
}

@test "emit: the forge context is recorded as strings in CI" {
  export CI_MERGE_REQUEST_IID=217 CI_COMMIT_SHA=abc123 CI_PIPELINE_ID=1401
  write_record selected impacted_areas 3 40 5 passed

  run record_field '{r: .run.review, c: .run.commit, p: .run.pipeline}'
  assert_success
  assert_struct '{"r":"217","c":"abc123","p":"1401"}'
}

@test "emit: a job that is one of several parallel jobs records its shard; one that is not records null" {
  unset CI_NODE_INDEX CI_NODE_TOTAL
  write_record selected impacted_areas 3 40 5 passed

  run record_field '.run.shard'
  assert_success
  assert_struct 'null'

  rm -f "$TESTING_METRICS_DIR"/*.json
  export CI_NODE_INDEX=2 CI_NODE_TOTAL=4
  write_record selected impacted_areas 3 40 5 passed

  run record_field '.run.shard'
  assert_success
  assert_struct '{"index":2,"total":4}'
}

@test "emit: dispatch being off is recorded, not omitted" {
  write_record full_suite no_labels 40 40 5 passed

  run record_field '.run.dispatch'
  assert_success
  assert_output 'false'
}

@test "emit: refuses a record the schema rejects, and writes nothing" {
  __emit_invalid__run="$(testing__metrics__begin)"
  @arr at27 lib
  @false at28
  @obj __emit_invalid__decision \
    '.mode' bogus \
    '.reason' impacted_areas \
    '.areas' "$at27" \
    '.dispatch' "$at28" \
    '.status' passed
  @arr at29
  run --separate-stderr testing__metrics__emit \
    "$__emit_invalid__run" \
    "$__emit_invalid__decision" \
    "$at29"
  assert_success
  assert_output ""
  [ ! -e "$TESTING_METRICS_DIR" ]
}

@test "emit: an unwritable directory warns and leaves the run alone" {
  deny_metrics_dir
  __emit_denied__run="$(testing__metrics__begin)"
  @arr at30
  @false at31
  @obj __emit_denied__decision \
    '.mode' full_suite \
    '.reason' forced \
    '.areas' "$at30" \
    '.dispatch' "$at31" \
    '.status' passed
  @arr at32
  run testing__metrics__emit \
    "$__emit_denied__run" \
    "$__emit_denied__decision" \
    "$at32"
  assert_success
  assert_output --partial "cannot create"
}

@test "emit: a second call in the same shell does not inherit the first call's suites" {
  CI_JOB_ID=1 write_record selected impacted_areas 2 40 5 passed
  __emit_second__run="$(testing__metrics__begin)"
  @arr at33
  @false at34
  @obj __emit_second__decision \
    '.mode' none \
    '.reason' no_impacted_tests \
    '.areas' "$at33" \
    '.dispatch' "$at34" \
    '.status' passed
  @arr at35
  CI_JOB_ID=2 testing__metrics__emit \
    "$__emit_second__run" \
    "$__emit_second__decision" \
    "$at35" \
    > /dev/null

  run records_field 'map(.suites | length)'
  assert_success
  assert_struct '[1,0]'
}

@test "emit: started_at is an ISO-8601 UTC timestamp" {
  write_record full_suite forced 40 40 5 passed

  run record_text '.run.started_at'
  assert_success
  assert_output --regexp '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
}

#!/usr/bin/env bats

# Writing the escape check's verdict into a run's record
# (lib/testing/metrics/verdict.sh).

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

stage_record() {
  testing__metrics__fixture_staged_record "$TESTING_METRICS_DIR" "$@"
}

record_file() {
  printf '%s\n' "$TESTING_METRICS_DIR/20260816T120000Z-$1.json"
}

@test "testing__metrics__record_verdict: a clean verdict is an empty escapes list on the record" {
  stage_record one selected impacted_areas 3 10 40

  @arr empty
  run --separate-stderr testing__metrics__record_verdict "$(record_file one)" "$empty"
  assert_success
  assert_equal "$(json_at "$(cat "$(record_file one)")" .escapes)" '[]'
}

@test "testing__metrics__record_verdict: each selector's own escapes go beside the verdict when given, and the record validates" {
  stage_record one selected impacted_areas 3 10 40

  run --separate-stderr testing__metrics__record_verdict "$(record_file one)" '["test/a.bats"]' '{"areas":[],"trace":["test/a.bats"]}'
  assert_success
  assert_equal "$(json_at "$(cat "$(record_file one)")" .selector_escapes)" '{"areas":[],"trace":["test/a.bats"]}'
  run @validate "$(cat "$(record_file one)")" "$SHELLOPS_DIR/schema/testing-metrics.schema.json"
  assert_success
}

@test "testing__metrics__record_verdict: the escapes found go on the record and the rest of it stands" {
  stage_record one selected impacted_areas 3 10 40

  @arr paths test/a.bats test/b.bats
  run --separate-stderr testing__metrics__record_verdict "$(record_file one)" "$paths"
  assert_success
  assert_equal "$(json_at "$(cat "$(record_file one)")" .escapes)" '["test/a.bats","test/b.bats"]'
  assert_equal "$(json_at "$(cat "$(record_file one)")" .selection.reason)" '"impacted_areas"'
}

@test "testing__metrics__record_verdict: the judged record still reads back through the schema" {
  stage_record one selected impacted_areas 3 10 40
  @arr paths test/a.bats
  testing__metrics__record_verdict "$(record_file one)" "$paths" 2> /dev/null

  run testing__metrics__records
  assert_success
  assert_equal "$(plucked "$output" .escapes)" '[["test/a.bats"]]'
}

@test "testing__metrics__record_verdict: a missing record is a warning, not a failure" {
  @arr empty
  run --separate-stderr testing__metrics__record_verdict "$TESTING_METRICS_DIR/none.json" "$empty"
  assert_success
  assert_equal "$(grep -c 'no verdict written' <<< "$stderr")" 1
}

@test "testing__metrics__record_verdict: a verdict the schema rejects is refused and the record stands" {
  stage_record one selected impacted_areas 3 10 40

  @obj x '.x' 1
  run --separate-stderr testing__metrics__record_verdict "$(record_file one)" "$x"
  assert_success
  assert_equal "$(grep -c 'refusing to write a verdict' <<< "$stderr")" 1
  assert_equal "$(has_member "$(cat "$(record_file one)")" . escapes)" 'false'
}

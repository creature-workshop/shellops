#!/usr/bin/env bats

# The scorecard's rollout block: the numbers aggregated from the per-run metrics
# records, and how the report renders them. The mapping half is covered by
# test/testing-scorecard.bats.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/scorecard/api.sh"
  import "$SHELLOPS_DIR/lib/testing/metrics/fixtures.sh"

  @is_true "$(testing__adapter_registered shellspec)" || testing__register_adapter shellspec

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"
}

teardown() {
  rm -rf "${TEST_TMP:-}" "${TEST_PROJ:-}"
  return 0
}

shellspec_run_selected() { :; }
shellspec_run_all() { :; }
shellspec_suite_defaults() { echo '{}'; }
shellspec_suite_schema() {
  printf '%s' '{
    "type": "object",
    "required": ["runner"],
    "properties": {
      "runner": { "const": "shellspec" },
      "root": { "type": "string" },
      "glob": { "type": "string" }
    },
    "additionalProperties": false
  }'
}

# A repo whose mapping is complete: one code area with its test attached, plus an
# inert area for the manifest itself, so nothing in the mapping half of the
# report can be mistaken for a rollout finding.
make_mapped_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/spec/covered.spec"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "shellspec", "root": "spec", "glob": "*.spec" } },
  "areas": {
    "lib": { "source": "lib", "tests": { "unit": ["spec/covered.spec"] } },
    "manifest": { "source": "manifest.json", "tests": {} } } } }
JSON
}

#   $1 name  $2 mode  $3 reason  $4 selected  $5 total  $6 run seconds
stage_record() {
  mkdir -p "$TESTING_METRICS_DIR"
  @wrap __stage_record__wrap_1 "$1"
  @wrap __stage_record__wrap_2 2026-08-16T12:00:00Z
  @false __stage_record__false_3
  @obj __stage_record__obj_4 \
      '.id' "$__stage_record__wrap_1" \
      '.started_at' "$__stage_record__wrap_2" \
      '.duration_seconds' "$6" \
      '.status' passed \
      '.dispatch' "$__stage_record__false_3"
  println "$__stage_record__out"
  @arr __stage_record__arr_5 lib
  @obj __stage_record__obj_6 \
      '.mode' "$2" \
      '.reason' "$3" \
      '.areas' "$__stage_record__arr_5" \
      '.selected' "$4" \
      '.total' "$5"
  @arr __stage_record__arr_7
  @obj __stage_record__out \
    '.run' "$__stage_record__obj_4" \
    '.selection' "$__stage_record__obj_6" \
    '.suites' "$__stage_record__arr_7" \
    > "$TESTING_METRICS_DIR/20260816T120000Z-$1.json"
}

scorecard_field() {
  testing__scorecard__scorecard | jq -c "$1"
}

@test "scorecard: a repo with no recorded run carries no rollout block" {
  make_mapped_proj

  run scorecard_field 'has("rollout")'
  assert_success
  assert_output 'false'
}

@test "scorecard: recorded runs become the rollout block" {
  make_mapped_proj
  stage_record narrow selected impacted_areas 4 40 30
  stage_record wide full_suite no_labels 40 40 100

  run scorecard_field '.rollout | {runs, selection_ratio, seconds_saved}'
  assert_success
  assert_struct '{"runs":2,"selection_ratio":0.1,"seconds_saved":70}'
}

@test "scorecard render: the rollout is reported alongside the gaps" {
  make_mapped_proj
  stage_record narrow selected impacted_areas 4 40 30
  stage_record wide full_suite no_labels 40 40 100

  run testing__scorecard__render "$(testing__scorecard__scorecard)"
  assert_success
  assert_output --partial "rollout (2 runs: 1 selected, 1 full suite):"
  assert_output --partial "selection ratio: 10.0%"
  assert_output --partial "time saved: 1m"
  assert_output --partial "flaky tests (passed on retry): 0"
}

@test "scorecard render: with no records the rollout says so rather than zero" {
  make_mapped_proj

  run testing__scorecard__render "$(testing__scorecard__scorecard)"
  assert_success
  assert_output --partial "rollout: no runs recorded yet"
}

@test "scorecard render: the confidence line reports the clean streak against the gate, and the runs without a verdict" {
  make_mapped_proj
  stage_record a-judged selected impacted_areas 4 40 30
  @arr at8
  testing__metrics__fixture_verdict "$TESTING_METRICS_DIR" a-judged "$at8"
  stage_record b-open selected impacted_areas 4 40 30

  run testing__scorecard__render "$(testing__scorecard__scorecard)"
  assert_success
  assert_output --partial "confidence: 1 of 20 narrowed & inert runs in a row without missed failures, no escape recorded"
  assert_output --partial "narrowed & inert runs without a verdict: 1"
}

@test "scorecard: the rollout block carries the clean streak goal it is read against, the phase-1 gate by default" {
  make_mapped_proj
  stage_record narrow selected impacted_areas 4 40 30

  run scorecard_field '.rollout.clean_streak_goal'
  assert_success
  assert_output '20'
}

@test "scorecard: a caller's clean streak goal is the one the block carries and the report renders" {
  make_mapped_proj
  stage_record narrow selected impacted_areas 4 40 30
  @arr at9
  testing__metrics__fixture_verdict "$TESTING_METRICS_DIR" narrow "$at9"

  @obj at10 '.clean_streak_goal' 5
  run testing__scorecard__scorecard "$at10"
  assert_success
  assert_equal "$(jq '.rollout.clean_streak_goal' <<< "$output")" '5'

  @obj at11 '.clean_streak_goal' 5
  run testing__scorecard__render "$(testing__scorecard__scorecard "$at11")"
  assert_success
  assert_output --partial "confidence: 1 of 5 narrowed & inert runs in a row without missed failures, no escape recorded"
}

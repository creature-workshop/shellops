#!/usr/bin/env bats

# The markdown summary a comment carries. The mapping half of the
# report is covered by test/testing-scorecard.bats and the rollout block it
# reports by test/testing-scorecard-rollout.bats.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/scorecard/summary.sh"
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
# inert area for the manifest itself, so the summary's mapping section reads
# "complete" and a stray file is the only thing that can make it read otherwise.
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

# The same repo spelled for a runner cli/test actually imports, for the cases
# that run the CLI: a stub runner registered in this file's shell is not
# registered in the CLI's, and its suites validation would reject the manifest.
make_bats_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/test/covered.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } },
  "areas": {
    "lib": { "source": "lib", "tests": { "unit": ["test/covered.bats"] } },
    "manifest": { "source": "manifest.json", "tests": {} } } } }
JSON
}

make_unconfigured_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  echo '{}' > "$TEST_PROJ/manifest.json"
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

summary() {
  testing__scorecard__summary "$(testing__scorecard__scorecard)"
}

@test "summary: reports the mapping verdict and its gap counts" {
  make_mapped_proj

  run summary
  assert_success
  assert_output --partial "**Mapping:** 2 areas, complete"
  assert_output --partial "- unmapped files: 0"
  assert_output --partial "- orphan tests: 0"
}

@test "summary: an incomplete mapping is named as incomplete" {
  make_mapped_proj
  touch "$TEST_PROJ/stray.sh"

  run summary
  assert_success
  assert_output --partial "incomplete"
  assert_output --partial "- unmapped files: 1"
}

@test "summary: reports the rollout numbers and the most common selection reason" {
  make_mapped_proj
  stage_record narrow selected impacted_areas 4 40 30
  stage_record wide-one full_suite no_labels 40 40 100
  stage_record wide-two full_suite no_labels 40 40 100

  run summary
  assert_success
  assert_output --partial "**Rollout:** 3 runs (1 selected, 2 full suite)"
  assert_output --partial "- selection ratio: 10.0%"
  assert_output --partial "- flaky tests (passed on retry): 0"
  assert_output --partial "- most common selection reason: no_labels (2 runs)"
}

@test "summary: the confidence line reports the clean streak since the last escape, and the runs without a verdict" {
  make_mapped_proj
  stage_record a-open selected impacted_areas 4 40 30
  stage_record b-escaped selected impacted_areas 4 40 30
  @arr at8 test/x.bats
  testing__metrics__fixture_verdict "$TESTING_METRICS_DIR" b-escaped "$at8"
  stage_record c-clean selected impacted_areas 4 40 30
  @arr at9
  testing__metrics__fixture_verdict "$TESTING_METRICS_DIR" c-clean "$at9"

  run summary
  assert_success
  assert_output --partial "- confidence: 1 of 20 narrowed & inert runs in a row without missed failures since the escape at 2026-08-16T12:00:00Z"
  assert_output --partial "- narrowed & inert runs without a verdict: 1"
}

@test "summary: with no records the rollout section says nothing was recorded" {
  make_mapped_proj

  run summary
  assert_success
  assert_output --partial "**Rollout:** no runs recorded yet."
}

@test "summary: a repo with no testing config has nothing to summarize" {
  make_unconfigured_proj

  run summary
  assert_success
  assert_output --partial "nothing to score"
}

@test "cli: scorecard --markdown emits the summary" {
  make_bats_proj

  run "$SHELLOPS_DIR/cli/test" scorecard --markdown
  assert_success
  assert_output --partial "## Test selection"
  assert_output --partial "**Rollout:**"
}

@test "summary: counts the untested areas beside the other gaps" {
  make_mapped_proj

  run summary
  assert_success
  assert_output --partial "- untested areas: 0"
}

@test "summary: counts the undeclared directories as advisory beside the gating gaps" {
  make_mapped_proj

  run summary
  assert_success
  assert_output --partial "- undeclared directories (advisory): 0"
}

# The mapped repo with a stray file beside it, so the findings have an unmapped
# line to carry.
make_stray_proj() {
  make_mapped_proj
  touch "$TEST_PROJ/stray.sh"
}

@test "findings: list the findings behind the counts, and a clean mapping lists nothing" {
  make_stray_proj
  run testing__scorecard__findings "$(testing__scorecard__scorecard)"
  assert_success
  assert_output "- unmapped files: \`stray.sh\` (1)"

  run testing__scorecard__findings_section "$(testing__scorecard__scorecard)"
  assert_success
  assert_line --index 0 "**Findings:** 1"
  assert_line --index 1 "- unmapped files: \`stray.sh\` (1)"
  rm -rf "$TEST_PROJ"

  make_mapped_proj
  run testing__scorecard__findings_section "$(testing__scorecard__scorecard)"
  assert_success
  assert_output ""
}

# A scorecard with <count> trace gaps. Gap N is the file lib/N.sh, which N
# tests read, so the file that the most tests read has the highest number.
scorecard_with_trace_gaps() {
  jq -n --argjson count "$1" \
    '{configured: true, gaps: {trace_gaps: [range(1; $count + 1) | {file: "lib/\(.).sh", area: "lib", tests: [range(0; .)]}]}}'
}

@test "findings_section: gives the total, lists 10 findings of 12 with the file that the most tests read first, and says 2 are left out" {
  run testing__scorecard__findings_section "$(scorecard_with_trace_gaps 12)"
  assert_success
  assert_line --index 0 "**Findings:** 12"
  assert_line --index 1 --partial "\`lib/12.sh\` falls to \`lib\`; 12 test(s)"
  assert_line --index 10 --partial "\`lib/3.sh\` falls to \`lib\`; 3 test(s)"
  assert_line --index 11 "- and 2 others..."
  [ "${#lines[@]}" -eq 12 ]
}

@test "findings_section: says 1 other is left out of 11" {
  run testing__scorecard__findings_section "$(scorecard_with_trace_gaps 11)"
  assert_success
  assert_line --index 0 "**Findings:** 11"
  assert_line --index 11 "- and 1 other..."
}

@test "findings_section: lists all 10 findings of 10, and leaves none out" {
  run testing__scorecard__findings_section "$(scorecard_with_trace_gaps 10)"
  assert_success
  assert_line --index 0 "**Findings:** 10"
  refute_line --partial "and "
  [ "${#lines[@]}" -eq 11 ]
}

@test "findings: lists every finding, however many there are" {
  run testing__scorecard__findings "$(scorecard_with_trace_gaps 12)"
  assert_success
  [ "${#lines[@]}" -eq 12 ]
}

@test "cli: scorecard --markdown --findings appends the findings to the summary" {
  make_bats_proj
  touch "$TEST_PROJ/stray.sh"

  run "$SHELLOPS_DIR/cli/test" scorecard --markdown --findings
  assert_success
  assert_output --partial "**Mapping:**"
  assert_output --partial "**Findings:** 1"
  assert_output --partial "- unmapped files: \`stray.sh\` (1)"
}

@test "cli: scorecard --clean-streak-goal reads the streak against the given count, and refuses a count that is not one" {
  make_bats_proj
  stage_record narrow selected impacted_areas 4 40 30

  run "$SHELLOPS_DIR/cli/test" scorecard --markdown --clean-streak-goal 5
  assert_success
  assert_output --partial "- confidence: 0 of 5 narrowed & inert runs in a row without missed failures, no escape recorded"

  run "$SHELLOPS_DIR/cli/test" scorecard --clean-streak-goal five
  assert_failure
  assert_output --partial "--clean-streak-goal takes a whole number of runs"
}

@test "cli: scorecard takes one mode, --findings alone means the summary with findings, and --findings with --json is refused" {
  make_bats_proj
  touch "$TEST_PROJ/stray.sh"

  run "$SHELLOPS_DIR/cli/test" scorecard --json --check
  assert_failure
  assert_output --partial "unexpected argument '--check'"

  run "$SHELLOPS_DIR/cli/test" scorecard --findings
  assert_success
  assert_output --partial "## Test selection"
  assert_output --partial "**Findings:** 1"

  run "$SHELLOPS_DIR/cli/test" scorecard --json --findings
  assert_failure
  assert_output --partial "--findings goes with --markdown"
}

#!/usr/bin/env bats
# Every project helper sets $PROJ inside a bats subshell, and the findings
# lines are asserted as the markdown they are, backticks included:
# shellcheck disable=SC2030,SC2031,SC2016

# The scorecard's trace gaps: the audit of selection against the newest
# trace map, present only once a map has been recorded, advisory in the
# verdict, and rendered in the report, the summary and the findings. The
# mapping half of the report is covered by test/testing-scorecard.bats.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/scorecard/api.sh"
  import "$SHELLOPS_DIR/lib/testing/scorecard/gate.sh"
  import "$SHELLOPS_DIR/lib/testing/scorecard/summary.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_TRACE_DIR="$TEST_TMP/trace"
  unset TESTING_METRICS_DIR
}

teardown() {
  rm -rf "${TEST_TMP:-}" "${TEST_PROJ:-}"
  return 0
}

# A complete mapping spelled for the bats runner: lib.alpha and lib.beta each
# list their own test, and the manifest is inert.
make_mapped_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib/alpha" "$TEST_PROJ/lib/beta" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/alpha/a.sh" "$TEST_PROJ/lib/beta/b.sh" "$TEST_PROJ/test/alpha.bats" "$TEST_PROJ/test/beta.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } },
  "areas": {
    "lib": { "source": null, "areas": {
      "alpha": { "source": "lib/alpha", "tests": { "unit": ["test/alpha.bats"] } },
      "beta": { "source": "lib/beta", "tests": { "unit": ["test/beta.bats"] } } } },
    "manifest": { "source": "manifest.json", "tests": {} } } } }
JSON
}

# A map in which test/beta.bats read lib/alpha/a.sh, which lib.alpha does not
# select it for, and test/alpha.bats read only its own area.
stage_map() {
  mkdir -p "$TESTING_TRACE_DIR"
  cat > "$TESTING_TRACE_DIR/20260918T200000Z-9fa43442.json" <<'JSON'
{ "commit": "9fa43442", "recorded_at": "2026-09-18T20:00:00Z", "tracer": "strace",
  "suites": { "unit": { "runner": "bats", "tests": {
    "test/alpha.bats": { "commit": "9fa43442", "status": "passed", "reads": ["lib/alpha/a.sh"], "probes": [], "execs": ["bash"], "connects": [] },
    "test/beta.bats": { "commit": "9fa43442", "status": "passed", "reads": ["lib/beta/b.sh", "lib/alpha/a.sh", "manifest.json"], "probes": [], "execs": ["bash"], "connects": [] } } } } }
JSON
}

# A map in which test/beta.bats connected out and started curl, in the unit
# suite the manifest leaves in tree.
stage_reaching_map() {
  mkdir -p "$TESTING_TRACE_DIR"
  cat > "$TESTING_TRACE_DIR/20260918T200000Z-9fa43442.json" <<'JSON'
{ "commit": "9fa43442", "recorded_at": "2026-09-18T20:00:00Z", "tracer": "strace",
  "suites": { "unit": { "runner": "bats", "tests": {
    "test/alpha.bats": { "commit": "9fa43442", "status": "passed", "reads": ["lib/alpha/a.sh"], "probes": [], "execs": ["bash"], "connects": ["127.0.0.1"] },
    "test/beta.bats": { "commit": "9fa43442", "status": "passed", "reads": ["lib/beta/b.sh"], "probes": [], "execs": ["bash", "curl"], "connects": ["93.184.216.34"] } } } } }
JSON
}

@test "scorecard: without a map the report carries no trace gaps at all" {
  make_mapped_proj
  run testing__scorecard__scorecard
  assert_success
  assert_equal "$(jq -c '.gaps | has("trace_gaps")' <<< "$output")" false
  assert_equal "$(jq -c '.summary | has("trace_gaps")' <<< "$output")" false
  assert_equal "$(jq -c '.gaps | has("reach_gaps")' <<< "$output")" false
}

@test "scorecard: a suite seen reaching out of tree and not marked so is a reach gap, advisory, on the report, the summary and the findings" {
  make_mapped_proj
  stage_reaching_map
  scorecard="$(testing__scorecard__scorecard)"
  assert_equal "$(jq -c '.gaps.reach_gaps' <<< "$scorecard")" '[{"suite":"unit","tests":[{"test":"test/beta.bats","connects":["93.184.216.34"],"execs":["curl"]}]}]'
  assert_equal "$(jq -c '.summary.reach_gaps' <<< "$scorecard")" 1
  assert_equal "$(jq -c '.summary.trace_gaps' <<< "$scorecard")" 0

  run testing__scorecard__verdict "$scorecard"
  assert_line advisory
  assert_line --partial "with 1 suite(s) seen reaching outside their process tree"

  run testing__scorecard__summary "$scorecard"
  assert_line "- suites reaching out of tree unmarked (advisory): 1"

  run testing__scorecard__findings "$scorecard"
  assert_line '- reaching out of tree (advisory): suite `unit` is not marked `out_of_tree`; 1 test(s) reached an address or a program the trace cannot follow (`93.184.216.34`, `curl`)'

  run testing__scorecard__render "$scorecard"
  assert_line "  reaching out of tree (advisory): suite unit is not marked out_of_tree, and 1 test(s) reached an address or a program the trace cannot follow"
}

@test "scorecard: a suite marked out_of_tree is what it says and is no reach gap" {
  make_mapped_proj
  stage_reaching_map
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats", "reach": "out_of_tree" } },
  "areas": {
    "lib": { "source": null, "areas": {
      "alpha": { "source": "lib/alpha", "tests": { "unit": ["test/alpha.bats"] } },
      "beta": { "source": "lib/beta", "tests": { "unit": ["test/beta.bats"] } } } },
    "manifest": { "source": "manifest.json", "tests": {} } } } }
JSON
  run testing__scorecard__scorecard
  assert_success
  assert_equal "$(jq -c '.gaps.reach_gaps' <<< "$output")" '[]'
  assert_equal "$(jq -c '.summary.reach_gaps' <<< "$output")" 0
}

@test "scorecard: with a map the report names each file a test read that a change to would not select it, and counts them" {
  make_mapped_proj
  stage_map
  run testing__scorecard__scorecard
  assert_success
  assert_equal "$(jq -c '.gaps.trace_gaps' <<< "$output")" '[{"file":"lib/alpha/a.sh","area":"lib.alpha","tests":["test/beta.bats"]},{"file":"manifest.json","area":"manifest","tests":["test/beta.bats"]}]'
  assert_equal "$(jq -c '.summary.trace_gaps' <<< "$output")" 2
  assert_equal "$(jq -c '.summary.ready' <<< "$output")" true
}

@test "verdict: trace gaps on a complete mapping are advisory, and the check exits 2" {
  make_mapped_proj
  stage_map
  scorecard="$(testing__scorecard__scorecard)"
  run testing__scorecard__verdict "$scorecard"
  assert_line advisory
  assert_line --partial "with 2 file(s) the trace map reads"

  run "$SHELLOPS_DIR/cli/test" scorecard --check
  assert_failure 2
  [[ "$output" == *"trace gap (advisory): lib/alpha/a.sh falls to lib.alpha, read by 1 test(s) a change there would not select"* ]]
}

@test "summary and findings: the count beside the other gaps, and a line per file naming the area" {
  make_mapped_proj
  stage_map
  scorecard="$(testing__scorecard__scorecard)"
  run testing__scorecard__summary "$scorecard"
  assert_line "- trace gaps (advisory): 2"

  run testing__scorecard__findings "$scorecard"
  assert_line '- trace gap (advisory): `lib/alpha/a.sh` falls to `lib.alpha`; 1 test(s) read it that a change there would not select'
  assert_line '- trace gap (advisory): `manifest.json` falls to `manifest`; 1 test(s) read it that a change there would not select'
}

@test "summary: without a map the trace line is absent" {
  make_mapped_proj
  run testing__scorecard__summary "$(testing__scorecard__scorecard)"
  refute_line --partial "trace gaps"
}

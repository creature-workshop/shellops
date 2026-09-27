#!/usr/bin/env bats
# Every project helper sets $PROJ inside a bats subshell:
# shellcheck disable=SC2030,SC2031

# The report-scorecard action's gate and its comment. The scorecard itself is
# covered by test/testing-scorecard.bats; these cases stop before any network
# call.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/metrics/fixtures.sh"

  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN
  unset TESTING_METRICS_DIR
}

teardown() {
  rm -rf "${TEST_PROJ:-}"
  return 0
}

# A complete mapping: one code area with its test listed.
make_ready_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/test/covered.bats"
  echo '{ "testing": { "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } }, "areas": { "lib": { "source": "lib", "tests": { "unit": ["test/covered.bats"] } }, "manifest": { "source": "manifest.json", "tests": {} } } } }' > "$TEST_PROJ/manifest.json"
}

# The same, plus a stray file no area maps.
make_incomplete_proj() {
  make_ready_proj
  touch "$TEST_PROJ/stray.sh"
}

# A lib grouper with one declared child and one directory nothing declares.
make_advisory_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib/alpha" "$TEST_PROJ/lib/beta" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/alpha/a.sh" "$TEST_PROJ/lib/beta/b.sh" "$TEST_PROJ/test/lib.bats" "$TEST_PROJ/test/alpha.bats"
  echo '{ "testing": { "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } }, "areas": { "lib": { "source": "lib", "full_suite": true, "tests": { "unit": ["test/lib.bats"] }, "areas": { "alpha": { "source": "lib/alpha", "full_suite": false, "tests": { "unit": ["test/alpha.bats"] } } } }, "manifest": { "source": "manifest.json", "tests": {} } } } }' > "$TEST_PROJ/manifest.json"
}

# Runs the action's main with the forge stubbed: the comment post prints the
# body it was handed on stderr, prefixed, so a test can read what was posted,
# and fails when POST_RC says so. The sourcing run of the script scores the
# project once without a review context and is discarded.
run_main_with_stubbed_forge() {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    PROJ="$PROJ" \
    POST_RC="${POST_RC:-0}" \
    REVIEW="${REVIEW-42}" \
    TOKEN="${TOKEN-tok}" \
    bash -uo pipefail <<'EOF'
unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN
source "$SHELLOPS_DIR/actions/testing/report-scorecard" > /dev/null 2>&1 || true
forge__create_review_comment() { printf 'POSTED: %s\n' "$2" >&2; [ "$POST_RC" -eq 0 ] && printf '{"id":7}\n'; return "$POST_RC"; }
[ -z "$REVIEW" ] || export FORGE_REVIEW_IID="$REVIEW"
[ -z "$TOKEN" ] || export FORGE_PR_TOKEN="$TOKEN"
export CI_JOB_NAME="shellops/testing/scorecard" CI_PIPELINE_ID=9
main
EOF
}

@test "report-scorecard: a complete mapping posts nothing and exits 0" {
  make_ready_proj
  run_main_with_stubbed_forge
  assert_success
  assert_output --partial "ready: yes"
  refute_output --partial "POSTED:"
}

@test "report-scorecard: an incomplete mapping posts the summary, the block verdict and the findings, and exits 1" {
  make_incomplete_proj
  run_main_with_stubbed_forge
  [ "$status" -eq 1 ]
  assert_output --partial "POSTED: ## Test selection"
  assert_output --partial "**Mapping:** 2 areas, incomplete"
  assert_output --partial "**Verdict:** mapping incomplete, this review is blocked"
  assert_output --partial "**Findings:**"
  assert_output --partial "- unmapped files: \`stray.sh\` (1)"
  assert_output --partial "Full report in the \`shellops/testing/scorecard\` job of pipeline 9."
  assert_output --partial "Posted the scorecard verdict on review 42."
}

@test "report-scorecard: an advisory finding posts the warning verdict and exits 2" {
  make_advisory_proj
  run_main_with_stubbed_forge
  [ "$status" -eq 2 ]
  assert_output --partial "**Mapping:** 3 areas, complete"
  assert_output --partial "**Verdict:** your testing areas could probably be narrower."
  assert_output --partial "- undeclared directory (advisory): \`lib/beta\` falls to \`lib\`; declare \`lib.beta\` with source \`lib/beta\`"
}

@test "report-scorecard: outside a review the verdict stays in the log, with its code" {
  make_incomplete_proj
  REVIEW="" run_main_with_stubbed_forge
  [ "$status" -eq 1 ]
  assert_output --partial "No code review context; the verdict stays in the log."
  refute_output --partial "POSTED:"
}

@test "report-scorecard: without a token the verdict stays in the log, with its code" {
  make_incomplete_proj
  TOKEN="" run_main_with_stubbed_forge
  [ "$status" -eq 1 ]
  assert_output --partial "FORGE_PR_TOKEN not set; the verdict stays in the log."
  refute_output --partial "POSTED:"
}

@test "report-scorecard: a failed post is logged and leaves the code alone" {
  make_incomplete_proj
  POST_RC=1 run_main_with_stubbed_forge
  [ "$status" -eq 1 ]
  assert_output --partial "Could not post the scorecard verdict on review 42"
}

@test "report-scorecard: --clean-streak-goal reads the rollout against the given count" {
  make_ready_proj
  testing__metrics__fixture_staged_record "$TEST_PROJ/.ops/testing-metrics" narrow selected impacted_areas 4 40 30

  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$PROJ" "$SHELLOPS_DIR/actions/testing/report-scorecard" --clean-streak-goal 7
  assert_success
  assert_output --partial "confidence: 0 of 7 narrowed & inert runs in a row without missed failures, no escape recorded"
}

@test "report-scorecard: an unknown option is refused with the usage" {
  make_ready_proj

  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$PROJ" "$SHELLOPS_DIR/actions/testing/report-scorecard" --goal 7
  assert_failure
  assert_output --partial "Unknown option: --goal"
  assert_output --partial "Usage: action testing report-scorecard"
}

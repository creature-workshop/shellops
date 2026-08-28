#!/usr/bin/env bats

# The record-escapes action's gates and rendering. The join itself is covered
# by test/testing-escapes.bats; these cases stop before any network call.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN LINEAR_API_KEY
  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

run_action() {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    "$SHELLOPS_DIR/actions/testing/record-escapes"
}

@test "record-escapes: no review context is a skip" {
  run_action
  assert_success
  assert_output --partial "No code review context, skipping."
}

@test "record-escapes: no token is a skip" {
  export FORGE_REVIEW_IID=42
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    FORGE_REVIEW_IID=42 \
    "$SHELLOPS_DIR/actions/testing/record-escapes"
  assert_success
  assert_output --partial "FORGE_PR_TOKEN not set, skipping."
}

@test "record-escapes: no metrics record is a skip" {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    FORGE_REVIEW_IID=42 \
    FORGE_PR_TOKEN=tok \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    "$SHELLOPS_DIR/actions/testing/record-escapes"
  assert_success
  assert_output --partial "No metrics record"
}

@test "record-escapes: the comment names each escaped test and the areas" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID
source "$SHELLOPS_DIR/actions/testing/record-escapes" > /dev/null 2>&1
record='{"selection":{"areas":["lib.structs"],"reason":"impacted_areas"},"run":{"pipeline":"9","commit":"abc"}}'
comment_body '["test/a.bats","test/b.bats"]' "$record"
EOF
  assert_success
  assert_output --partial "## Would-be escape"
  assert_output --partial "areas: lib.structs"
  assert_output --partial "- \`test/a.bats\`"
  assert_output --partial "- \`test/b.bats\`"
  assert_output --partial "the escape-free count restarts"
}

@test "record-escapes: the ticket title counts the tail beyond the first test" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID
source "$SHELLOPS_DIR/actions/testing/record-escapes" > /dev/null 2>&1
ticket_title '["test/a.bats","test/b.bats","test/c.bats"]' 42
ticket_title '["test/a.bats"]' 42
EOF
  assert_success
  assert_line --index 0 "Would-be escape: test/a.bats (+2 more) on !42"
  assert_line --index 1 "Would-be escape: test/a.bats on !42"
}

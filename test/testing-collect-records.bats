#!/usr/bin/env bats

# The collect-records action's gate, arguments and report. The collection
# itself is covered by test/testing-metrics-collect.bats; these cases stop
# before any network call.

setup() {
  load helpers/json_setup.bash
  unset FORGE_ADMIN_TOKEN
  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

@test "collect-records: no token is a skip" {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    "$SHELLOPS_DIR/actions/testing/collect-records"
  assert_success
  assert_output --partial "FORGE_ADMIN_TOKEN not set, skipping."
}

# Runs main with the collection stubbed to print what it was asked for and
# answer a fixed tally, the forge's default branch stubbed, and the clock
# stubbed so the default window has a known start.
run_main_with_stubbed_collection() {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    ARGS="$*" \
    bash -uo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_ADMIN_TOKEN
source "$SHELLOPS_DIR/actions/testing/collect-records" > /dev/null 2>&1
testing__metrics__collect() {
  @get token "$1" '.token'
  printf 'COLLECT token=%s since=%s branch=%s\n' "$token" "$2" "$3" >&2
  @obj tally '.reviews' 3 '.records' 1 '.held' 1 '.skipped' 1
  println "$tally"
}
forge__default_branch() { printf 'main\n'; }
time__utc_timestamp_days_ago() { printf '%s days ago\n' "$1"; }
export FORGE_ADMIN_TOKEN=tok
# shellcheck disable=SC2086
main $ARGS
EOF
}

@test "collect-records: collects the last thirty days of the default branch and reports the tally" {
  run_main_with_stubbed_collection
  assert_success
  assert_output --partial "COLLECT token=tok since=30 days ago branch=main"
  assert_output --partial "Collected 1 record(s) from 3 review(s) merged into 'main' since 30 days ago; 1 already held, 1 skipped."
}

@test "collect-records: --since and --branch choose the window and the branch" {
  run_main_with_stubbed_collection --since 2026-08-01T00:00:00Z --branch release
  assert_success
  assert_output --partial "COLLECT token=tok since=2026-08-01T00:00:00Z branch=release"
}

@test "collect-records: an unknown option is a failure that shows the usage" {
  run_main_with_stubbed_collection --window 3
  assert_failure
  assert_output --partial "Unknown option: --window"
  assert_output --partial "Usage: action testing collect-records"
}

@test "collect-records: --help shows the usage and stops" {
  run_main_with_stubbed_collection --help
  assert_success
  assert_output --partial "Usage: action testing collect-records"
  refute_output --partial "COLLECT"
}

@test "collect-records: a collection that cannot be made exits 2, the advisory status" {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    bash -uo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_ADMIN_TOKEN
source "$SHELLOPS_DIR/actions/testing/collect-records" > /dev/null 2>&1
testing__metrics__collect() { return 1; }
forge__default_branch() { printf 'main\n'; }
export FORGE_ADMIN_TOKEN=tok
main
EOF
  [ "$status" -eq 2 ]
}

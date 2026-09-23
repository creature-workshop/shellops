#!/usr/bin/env bats

# Where a run's record lives (lib/testing/metrics/location.sh).

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/metrics/api.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

@test "metrics_dir: defaults under the project root" {
  unset TESTING_METRICS_DIR
  run testing__metrics__dir
  assert_success
  assert_output "$PROJ/.ops/testing-metrics"
}

@test "metrics_dir: TESTING_METRICS_DIR overrides it" {
  run testing__metrics__dir
  assert_success
  assert_output "$TEST_TMP/metrics"
}

@test "metrics_dir: an empty TESTING_METRICS_DIR falls back to the default" {
  export TESTING_METRICS_DIR=""
  run testing__metrics__dir
  assert_success
  assert_output "$PROJ/.ops/testing-metrics"
}

@test "filename: filename-safe timestamp, then the run id against same-second collisions" {
  export CI_JOB_ID=7
  run __testing__metrics__filename "2026-08-16T12:00:00Z"
  assert_success
  assert_output "20260816T120000Z-7.json"
}

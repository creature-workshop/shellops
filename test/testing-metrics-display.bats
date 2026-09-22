#!/usr/bin/env bats

# The shared spellings of the rollout numbers (lib/testing/metrics/display.sh).

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/metrics/api.sh"
}

@test "ratio_display: a ratio reads as tenths of a percent" {
  run testing__metrics__ratio_display 3 40
  assert_success
  assert_output '7.5%'
}

@test "ratio_display: an uncounted ratio reads as unavailable" {
  run testing__metrics__ratio_display null 40
  assert_success
  assert_output 'n/a'
}

@test "ratio_display: a zero denominator does not divide" {
  run testing__metrics__ratio_display 0 0
  assert_success
  assert_output 'n/a'
}

@test "minutes_display: seconds read as whole minutes" {
  run testing__metrics__minutes_display 400
  assert_success
  assert_output '7m'
}

@test "minutes_display: an unmeasured duration reads as unavailable" {
  run testing__metrics__minutes_display null
  assert_success
  assert_output 'n/a'
}

@test "minutes_display: rounds to the nearest whole minute" {
  run testing__metrics__minutes_display 29
  assert_success
  assert_output '0m'
  run testing__metrics__minutes_display 30
  assert_success
  assert_output '1m'
}

@test "ratio_display: tenths truncate rather than round up" {
  run testing__metrics__ratio_display 2 3
  assert_success
  assert_output '66.6%'
}

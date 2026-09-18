#!/usr/bin/env bats
# Covers lib/process: a watcher can tell whether the process it watches is
# still there, and a pid that has been reaped answers no.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/process/api.sh"
}

@test "process__alive: this shell is alive" {
  run process__alive "$$"
  assert_success
  assert_output "true"
}

@test "process__alive: a process that has ended and been reaped is not" {
  sleep 0 &
  local pid=$!
  wait "$pid"

  run process__alive "$pid"
  assert_success
  assert_output "false"
}

@test "process__alive: a pid nothing runs under is not" {
  run process__alive 2147483647
  assert_success
  assert_output "false"
}

@test "process__alive: a process that has ended but was never collected is not" {
  sh -c 'true & printf "%s\n" "$!" > "$1"; exec sleep 5' sh "$BATS_TEST_TMPDIR/pid" &
  keeper=$!
  sleep 0.3
  pid="$(cat "$BATS_TEST_TMPDIR/pid")"

  run process__alive "$pid"
  assert_success
  assert_output "false"

  kill "$keeper"
}

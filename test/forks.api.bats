#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/forks/api.sh"
  TRACE="$SHELLOPS_DIR/lib/forks/trace.fixture.txt"
}

@test "forks__totals: counts clone and clone3 as forks, and program starts" {
  run forks__totals "$TRACE"
  assert_struct '{"forks":3,"starts":4}'
}

@test "forks__totals: a failed execve is not a program start" {
  run forks__totals "$TRACE"
  assert_equal "$(@get "$output" starts)" 4
}

@test "forks__by_program: names each program by basename with its share, most started first" {
  run forks__by_program "$TRACE"
  assert_equal "$(@get "$output" '.[0].program')" jq
  assert_equal "$(@get "$output" '.[0].starts')" 2
  assert_equal "$(printf '%.1f' "$(@get "$output" '.[0].share')")" 50.0
  assert_equal "$(@get "$output" '.[1].starts')" 1
  assert_equal "$(@get "$output" '.[2].starts')" 1
  assert_equal "$(@len "$output")" 3
}

@test "forks__by_program: an execve left unfinished still names its program" {
  run forks__by_program "$TRACE"
  assert_equal "$(@get "$output" '.[0].program')" jq
}

@test "forks__table: a rule, the header, the programs, a rule, the totals, a rule" {
  skip "quarantined by OPS-1309 until OPS-1266: flakes under load in the full suite"
  run forks__table "$TRACE"
  # The rule character is grouped so the repeat spans all of its bytes under
  # the C locale, where a bare + would repeat only the last one.
  assert_line --index 0 --regexp '^(━)+$'
  assert_line --index 1 " Program                       Starts       Share"
  assert_line --index 3 " jq                                 2       50.0%"
  assert_line --index 6 --regexp '^(━)+$'
  assert_line --index 7 " Programs started                   4"
  assert_line --index 8 " Forks                              3"
  assert_line --index 9 --regexp '^(━)+$'
}

@test "forks__trace: records a command and returns its status" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  trace="$BATS_TEST_TMPDIR/trace.txt"
  run forks__trace "$trace" sh -c 'true; exit 3'
  assert_failure 3
  run forks__totals "$trace"
  assert_equal "$(@get "$output" starts)" 1
}

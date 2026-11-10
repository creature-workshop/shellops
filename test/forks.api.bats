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
  @get at1 "$output" starts
  assert_equal "$at1" 4
}

@test "forks__by_program: names each program by basename with its share, most started first" {
  run forks__by_program "$TRACE"
  @get at2 "$output" '.[0].program'
  assert_equal "$at2" jq
  @get at3 "$output" '.[0].starts'
  assert_equal "$at3" 2
  @get at4 "$output" '.[0].share'
  assert_equal "$(printf '%.1f' "$at4")" 50.0
  @get at5 "$output" '.[1].starts'
  assert_equal "$at5" 1
  @get at6 "$output" '.[2].starts'
  assert_equal "$at6" 1
  @len at7 "$output"
  assert_equal "$at7" 3
}

@test "forks__by_program: an execve left unfinished still names its program" {
  run forks__by_program "$TRACE"
  @get at8 "$output" '.[0].program'
  assert_equal "$at8" jq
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
  @get at9 "$output" starts
  assert_equal "$at9" 1
}

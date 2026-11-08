#!/usr/bin/env bats
# lib/self/lock: the lock's path and presence; the empty lock when a
# repository has none; a write in the fixed shape, seeds first and every
# other section alphabetically, that a plain shell read of one line
# answers; any section by name; and a write that keeps what it does not
# set.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/lock/api.sh"
  OWNER="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$OWNER"
}

@test "self__lock__path: the lock under the root given, and under PROJ when none" {
  run self__lock__path "$OWNER"
  assert_success
  assert_output "$OWNER/.ops/lock"

  PROJ="$OWNER" run self__lock__path
  assert_success
  assert_output "$OWNER/.ops/lock"
}

@test "self__lock__present: false before a write, true after" {
  run self__lock__present "$OWNER"
  assert_output "false"

  self__lock__set_seeds 42 43 "$OWNER"
  run self__lock__present "$OWNER"
  assert_output "true"
}

@test "self__lock__read: the empty lock, with no section, when the repository has none" {
  run self__lock__read "$OWNER"
  assert_success
  assert_struct "{}"
}

@test "self__lock__write: the fixed shape, the seeds first under their own key, one member per line" {
  self__lock__set_seeds 42 43 "$OWNER"
  run cat "$OWNER/.ops/lock"
  assert_success
  assert_line --index 0 "{"
  assert_line --index 1 '  "seeds": {'
  assert_line --index 2 '    "doc": 42,'
  assert_line --index 3 '    "line": 43'
  assert_line --index 4 '  }'
  assert_line --index 5 "}"
}

@test "self__lock__seed: each seed reads back from the lock's own line, and nothing reads from no lock" {
  run self__lock__seed doc "$OWNER"
  assert_success
  assert_output ""

  self__lock__set_seeds 42 43 "$OWNER"
  run self__lock__seed doc "$OWNER"
  assert_output "42"
  run self__lock__seed line "$OWNER"
  assert_output "43"
}

@test "self__lock__set_seeds: keeps the sections the lock already holds" {
  @obj at1 '.first' true
  self__lock__set_section alpha "$at1" "$OWNER"
  self__lock__set_seeds 7 8 "$OWNER"

  run self__lock__read "$OWNER"
  @get at2 "$output" '.seeds.doc'
  assert_equal "$at2" "7"
  @get at3 "$output" '.alpha.first'
  assert_equal "$at3" "true"
}

@test "self__lock__write: a lock that already reads so is left untouched" {
  self__lock__set_seeds 42 43 "$OWNER"
  touch -d '2000-01-01' "$OWNER/.ops/lock"
  self__lock__set_seeds 42 43 "$OWNER"
  [ "$(date -r "$OWNER/.ops/lock" +%Y)" = "2000" ]
}

@test "self__lock__get_section and self__lock__set_section: a section reads back from the lock, seeds first and every other section in alphabetical order, and the empty map reads from no lock" {
  run self__lock__get_section intake "$OWNER"
  assert_success
  assert_struct "{}"

  @obj at4 '.latest' 1.2.3
  self__lock__set_section release "$at4" "$OWNER"
  @obj at5 '.id' in-1 '.address' abc@intake.linear.app
  @obj at6 '.["docs@example.com"]' "$at5"
  self__lock__set_section intake "$at6" "$OWNER"
  @obj at7 '.first' true
  self__lock__set_section alpha "$at7" "$OWNER"
  self__lock__set_seeds 42 43 "$OWNER"
  run self__lock__get_section intake "$OWNER"
  assert_success
  @get at8 "$output" '.["docs@example.com"].id'
  assert_equal "$at8" "in-1"
  @get at9 "$output" '.["docs@example.com"].address'
  assert_equal "$at9" "abc@intake.linear.app"

  run cat "$OWNER/.ops/lock"
  assert_line --index 1 '  "seeds": {'
  assert_line --index 5 '  "alpha": {'
  assert_line --index 8 '  "intake": {'
  assert_line --index 14 '  "release": {'

  run self__lock__get_section release "$OWNER"
  @get at10 "$output" '.latest'
  assert_equal "$at10" "1.2.3"
}

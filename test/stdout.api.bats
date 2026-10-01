#!/usr/bin/env bats

# lib/stdout/api.sh: println writes each argument as its own line on stdout
# and nothing on stderr, since stdout is the return channel.

setup() {
  load helpers/setup.bash
}

@test "println: prints each argument as its own line on stdout" {
  run println ready
  assert_success
  assert_output "ready"

  run println one two
  assert_success
  assert_line --index 0 "one"
  assert_line --index 1 "two"

  err="$({ println ready >/dev/null; } 2>&1)"
  assert_equal "$err" ""
}

@test "println: an absent argument prints an empty line" {
  run println
  assert_success
  assert_output ""
}

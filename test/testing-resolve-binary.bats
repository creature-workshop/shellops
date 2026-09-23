#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/binary.sh"

  TEST_DIR="$BATS_TEST_TMPDIR"
}

# Writes an executable stub at $TEST_DIR/$1 and echoes its absolute path.
write_binary() {
  mkdir -p "$TEST_DIR/$(dirname "$1")"
  printf '#!/bin/sh\n' > "$TEST_DIR/$1"
  chmod +x "$TEST_DIR/$1"
  printf '%s' "$TEST_DIR/$1"
}

@test "resolve: picks the first executable candidate" {
  local first second
  first="$(write_binary vendored/tool)"
  second="$(write_binary fallback/tool)"

  run testing__resolve_binary tool "$first" "$second"
  assert_success
  assert_output "$first"
}

@test "resolve: skips missing candidates for the next one" {
  local second
  second="$(write_binary fallback/tool)"

  run testing__resolve_binary tool "$TEST_DIR/absent/tool" "$second"
  assert_success
  assert_output "$second"
}

@test "resolve: skips a non-executable candidate" {
  local second
  touch "$TEST_DIR/plain-file"
  second="$(write_binary fallback/tool)"

  run testing__resolve_binary tool "$TEST_DIR/plain-file" "$second"
  assert_success
  assert_output "$second"
}

@test "resolve: falls back to the name on PATH" {
  write_binary bin/sought-tool > /dev/null
  export PATH="$TEST_DIR/bin:$PATH"

  run testing__resolve_binary sought-tool "$TEST_DIR/absent/tool"
  assert_success
  assert_output "$TEST_DIR/bin/sought-tool"
}

@test "resolve: echoes nothing and fails when nothing resolves" {
  run testing__resolve_binary no-such-tool-anywhere "$TEST_DIR/absent/tool"
  assert_failure
  assert_output ""
}

#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031,SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/self/assert.sh"
}

@test "assert_tool: succeeds quietly when the tool is on PATH" {
  run self__assert_tool sh script "$(@obj '.version' '<version>')"
  assert_success
  assert_output ""
}

@test "assert_tool: renders the error, provision hint, and entry when missing" {
  function command() { return 1; }
  export -f command

  run self__assert_tool cargo-fuzz cargo-binstall \
    "$(@obj '.version' '<version>' '.args' '--disable-strategies compile')"
  assert_failure
  assert_output --partial "ERROR: cargo-fuzz is not installed"
  assert_output --partial "shell/ops install cargo-fuzz"
  assert_output --partial "To pin your own version, add it to your ops.lock:"
  assert_output --partial 'HINT:   "cargo-binstall": {'
  assert_output --partial 'HINT:     "cargo-fuzz": {'
  assert_output --partial 'HINT:       "version": "<version>",'
  assert_output --partial 'HINT:       "args": "--disable-strategies compile"'
}

@test "assert_tool: renders the entry as a fragment without outer braces" {
  function command() { return 1; }
  export -f command

  run self__assert_tool node script "$(@obj '.version' '<version>')"
  assert_failure
  refute_line "HINT: {"
  refute_line "HINT: }"
}

@test "assert_tool: skips the entry suggestion without a channel" {
  function command() { return 1; }
  export -f command

  run self__assert_tool fnm "" "" \
    'The node entry already carries "needs": ["fnm"], so installing node pulls it in.'
  assert_failure
  assert_output --partial "ERROR: fnm is not installed"
  assert_output --partial "shell/ops install fnm"
  refute_output --partial "To pin your own version"
  assert_output --partial 'The node entry already carries "needs": ["fnm"]'
}

@test "assert_tool: renders extra hint lines after the entry" {
  function command() { return 1; }
  export -f command

  run self__assert_tool vercel script "$(@obj '.version' '<version>')" \
    "" \
    "The CLI runs on Node; provision that with the node tool."
  assert_failure
  assert_line --index 2 "HINT: "
  assert_output --partial "HINT: The CLI runs on Node; provision that with the node tool."
}

@test "hint_lock_entry: renders an empty entry for empty fields" {
  run self__hint_lock_entry mytool script ""
  assert_success
  assert_output --partial 'HINT:   "script": {'
  assert_output --partial 'HINT:     "mytool": {}'
}

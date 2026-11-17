#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031,SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/self/assert.sh"
}

@test "assert_tool: succeeds quietly when the tool is on PATH" {
  @obj version '.version' '<version>'
  run self__assert_tool sh script "$version"
  assert_success
  assert_output ""
}

@test "assert_tool: renders the error, provision hint, and entry when missing" {
  no_tools_installed

  @obj version '.version' '<version>' '.args' '--disable-strategies compile'
  run self__assert_tool cargo-fuzz cargo-binstall \
    "$version"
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
  no_tools_installed

  @obj version '.version' '<version>'
  run self__assert_tool node script "$version"
  assert_failure
  refute_line "HINT: {"
  refute_line "HINT: }"
}

@test "assert_tool: skips the entry suggestion without a channel" {
  no_tools_installed

  run self__assert_tool fnm "" "" \
    'The node entry already carries "needs": ["fnm"], so installing node pulls it in.'
  assert_failure
  assert_output --partial "ERROR: fnm is not installed"
  assert_output --partial "shell/ops install fnm"
  refute_output --partial "To pin your own version"
  assert_output --partial 'The node entry already carries "needs": ["fnm"]'
}

@test "assert_tool: renders extra hint lines after the entry" {
  no_tools_installed

  @obj version '.version' '<version>'
  run self__assert_tool vercel script "$version" \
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

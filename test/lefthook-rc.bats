#!/usr/bin/env bats
# Covers .lefthookrc: the file every installed git hook sources first caps
# the shell it runs in, so each hook command starts under the cap.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/process/memory_cap.sh"
}

@test "lefthook rc: sourcing it caps the hook's shell" {
  unset SHELLOPS_MEMORY_CAP_KB
  cd "$SHELLOPS_DIR"

  run sh -c '. ./.lefthookrc && ulimit -v'
  assert_success
  assert_output "$(process__memory_cap__kb)"
}

@test "lefthook rc: lefthook.yml names it" {
  run grep -c '^rc: \./\.lefthookrc$' "$SHELLOPS_DIR/lefthook.yml"
  assert_success
  assert_output "1"
}

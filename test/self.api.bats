#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031,SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/self/api.sh"
}

@test "tool_home: is the dot-dir under HOME when no tools root is set" {
  unset SHELLOPS_TOOLS_HOME
  HOME="$BATS_TEST_TMPDIR/home"

  run self_tool_home .fnm
  assert_success
  assert_output "$BATS_TEST_TMPDIR/home/.fnm"
}

@test "tool_home: drops the dot under SHELLOPS_TOOLS_HOME" {
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run self_tool_home .fnm
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/fnm"
}

@test "tool_home: keeps an undotted name under SHELLOPS_TOOLS_HOME" {
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run self_tool_home go
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/go"
}

@test "add_persistent_path: records a bin dir once" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self_add_persistent_path "/opt/tool/bin"
  self_add_persistent_path "/opt/tool/bin"

  run grep -c 'export PATH="/opt/tool/bin:$PATH"' "$PROJ/.opcache/env.sh"
  assert_output "1"
}

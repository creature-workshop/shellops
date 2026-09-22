#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031,SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/self/api.sh"
}

@test "tool_home: is the dot-dir under HOME when no tools root is set" {
  unset SHELLOPS_TOOLS_HOME
  HOME="$BATS_TEST_TMPDIR/home"

  run self__tool_home .fnm
  assert_success
  assert_output "$BATS_TEST_TMPDIR/home/.fnm"
}

@test "tool_home: drops the dot under SHELLOPS_TOOLS_HOME" {
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run self__tool_home .fnm
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/fnm"
}

@test "tool_home: keeps an undotted name under SHELLOPS_TOOLS_HOME" {
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run self__tool_home go
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/go"
}

@test "add_persistent_path: records a bin dir once" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self__add_persistent_path "/opt/tool/bin"
  self__add_persistent_path "/opt/tool/bin"

  run grep -c 'export PATH="/opt/tool/bin:$PATH"' "$PROJ/.ops/cache/env.sh"
  assert_output "1"
}

@test "add_persistent_path: spells a dir under PROJ from \${PROJ}, so the fragment survives a moved checkout" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self__add_persistent_path "$PROJ/.ops/cache/tools/fnm"

  run cat "$PROJ/.ops/cache/env.sh"
  assert_line 'export PATH="${PROJ}/.ops/cache/tools/fnm:$PATH"'
  refute_output --partial "$BATS_TEST_TMPDIR"
}

@test "add_persistent_path: a recorded dir resolves after the checkout moves" {
  export PROJ="$BATS_TEST_TMPDIR/before"
  mkdir -p "$PROJ/.ops/cache/tools/fnm"
  self__add_persistent_path "$PROJ/.ops/cache/tools/fnm"

  mv "$PROJ" "$BATS_TEST_TMPDIR/after"
  export PROJ="$BATS_TEST_TMPDIR/after"
  # shellcheck source=/dev/null
  . "$PROJ/.ops/cache/env.sh"

  [ "${PATH%%:*}" = "$BATS_TEST_TMPDIR/after/.ops/cache/tools/fnm" ]
}

@test "add_persistent_path: leaves a dir outside PROJ as it is" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self__add_persistent_path "$BATS_TEST_TMPDIR/projects/other/bin"

  run cat "$PROJ/.ops/cache/env.sh"
  assert_line "export PATH=\"$BATS_TEST_TMPDIR/projects/other/bin:\$PATH\""
}

@test "add_persistent_env: spells a value under PROJ from \${PROJ}" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self__add_persistent_env CARGO_HOME "$PROJ/.ops/cache/tools/cargo"

  run cat "$PROJ/.ops/cache/env.sh"
  assert_line 'export CARGO_HOME="${PROJ}/.ops/cache/tools/cargo"'
}

@test "add_persistent_env: records an export of the name and value" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self__add_persistent_env CARGO_HOME "/p/.ops/cache/tools/cargo"

  run cat "$PROJ/.ops/cache/env.sh"
  assert_line 'export CARGO_HOME="/p/.ops/cache/tools/cargo"'
}

@test "add_persistent_env: records the same name and value once" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self__add_persistent_env CARGO_HOME "/p/.ops/cache/tools/cargo"
  self__add_persistent_env CARGO_HOME "/p/.ops/cache/tools/cargo"

  run grep -c 'export CARGO_HOME=' "$PROJ/.ops/cache/env.sh"
  assert_output "1"
}

@test "add_persistent_env: appends a changed value below the old one, so the later export wins" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self__add_persistent_env CARGO_HOME "/first/cargo"
  self__add_persistent_env CARGO_HOME "/second/cargo"

  run tail -n 1 "$PROJ/.ops/cache/env.sh"
  assert_output 'export CARGO_HOME="/second/cargo"'
}

@test "add_persistent_env: writes nothing when given no name" {
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  self__add_persistent_env "" "/p/.ops/cache/tools/cargo"

  run test -f "$PROJ/.ops/cache/env.sh"
  assert_failure
}

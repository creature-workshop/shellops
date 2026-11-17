#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

# Covers the node_test runner: registration, the `node --test` command each
# run method builds, how the whole suite is found under the root, and the
# schema and defaults the suite config composes from.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/node_test/node_test.runner.op.sh"
  testing__load_runner node_test
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

# Creates a scoped project root and points $PROJ at it.
setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

# Installs a fake node first on PATH that echoes its argv and working
# directory, then exits with $1 (default 0).
write_node_stub() {
  local exit_code="${1:-0}"
  STUB_BIN="$TEST_PROJ/stub-bin"
  mkdir -p "$STUB_BIN"
  printf '#!/bin/sh\necho "node-stub $*"\npwd\nexit %s\n' "$exit_code" > "$STUB_BIN/node"
  chmod +x "$STUB_BIN/node"
  export PATH="$STUB_BIN:$PATH"
}

@test "register: the node_test plugin loads under its id, with no registration of its own" {
  assert_equal "$(testing__adapter_registered node_test)" true
}

@test "register: loading the plugin again does not double-register" {
  import "$SHELLOPS_DIR/lib/testing/frameworks/node_test/node_test.runner.op.sh"
  testing__load_runner node_test

  run testing__adapter_ids
  assert_success
  assert_struct '["node_test"]'
}

@test "run_selected: runs node --test over the given files, from \$PROJ" {
  setup_proj
  write_node_stub

  run node_test_run_selected "$(node_test_suite_defaults)" shell/lint/eslint/noTestId.test.js
  assert_success
  assert_line "node-stub --test shell/lint/eslint/noTestId.test.js"
  assert_line "$TEST_PROJ"
}

@test "run_selected: honors the suite's project_dir and passes the failure through" {
  setup_proj
  write_node_stub 1
  mkdir -p "$TEST_PROJ/web"
  @set cfg "$(node_test_suite_defaults)" '.project_dir' "web"

  run node_test_run_selected "$cfg" lib/a.test.js
  assert_failure
  assert_line "$TEST_PROJ/web"
}

@test "run_selected: fails when no test files are given" {
  setup_proj

  run node_test_run_selected "$(node_test_suite_defaults)"
  assert_failure
  assert_output --partial "no test files"
}

@test "run_selected: fails cleanly when no node exists" {
  setup_proj
  function command() { return 1; }
  export -f command

  run node_test_run_selected "$(node_test_suite_defaults)" lib/a.test.js
  assert_failure
  assert_output --partial "no node binary"
}

@test "run_all: runs every file under the root that matches the glob, skipping node_modules and hidden paths" {
  setup_proj
  write_node_stub
  mkdir -p "$TEST_PROJ/shell/lint/eslint" "$TEST_PROJ/node_modules/x" "$TEST_PROJ/.cache"
  touch "$TEST_PROJ/shell/lint/eslint/b.test.js" "$TEST_PROJ/shell/lint/eslint/a.test.js" "$TEST_PROJ/shell/lint/eslint/a.js"
  touch "$TEST_PROJ/node_modules/x/c.test.js" "$TEST_PROJ/.cache/d.test.js"

  run node_test_run_all "$(node_test_suite_defaults)"
  assert_success
  assert_line "node-stub --test shell/lint/eslint/a.test.js shell/lint/eslint/b.test.js"
}

@test "run_all: fails when nothing under the root matches" {
  setup_proj
  write_node_stub

  run node_test_run_all "$(node_test_suite_defaults)"
  assert_failure
  assert_output --partial "no test files under"
}

@test "suite_schema: pins the runner const and the file-layout fields" {
  local frag
  frag="$(node_test_suite_schema)"
  @get runner_const "$frag" '.properties.runner.const'
  assert_equal "$runner_const" "node_test"
  @get additional_properties "$frag" '.additionalProperties'
  assert_equal "$additional_properties" "false"
  @get type "$frag" '.properties.root.type'
  assert_equal "$type" "string"
}

@test "suite_defaults: *.test.js anywhere under the root" {
  local d
  d="$(node_test_suite_defaults)"
  @get runner "$d" '.runner'
  assert_equal "$runner" "node_test"
  @get root "$d" '.root'
  assert_equal "$root" "."
  @get glob "$d" '.glob'
  assert_equal "$glob" "*.test.js"
  assert_equal "$(json_at "$d" .discovery)" '["sibling","filename"]'
}

@test "strategies: node_test opts into the resolver's sibling and filename strategies" {
  assert_equal "$(json_of "$(node_test_strategies)")" '["sibling","filename"]'
}
